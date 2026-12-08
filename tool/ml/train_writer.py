"""Model B: SmolLM2-135M-Instruct fine-tuned to write a line's items, one per
output line. Loss is on the answer only.

The check: every item written must be a run of the line's own words, in
order. If any isn't, the whole answer is rejected and the line stays one item
(the app would fall back to its rules). Rejections are counted.

Usage: train_writer.py MODEL_DIR DATA_DIR OUT_DIR HARD_CASES [--epochs N]
"""

import argparse
import json
import random
import re
import sys
import time
from pathlib import Path

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

sys.path.insert(0, str(Path(__file__).parent))
from split_lines import items_from, lines_of, per_line_examples  # noqa: E402

PROMPT = "Split into separate tasks:\n{line}\nTasks:\n"
MAX_LEN = 160


def norm(text):
    return [w for w in (re.sub(r"[^0-9a-z]", "", t.lower()) for t in text.split()) if w]


def taken_from(line, items):
    words, pos = norm(line), 0
    for item in items:
        target = norm(item)
        if not target:
            return False
        for start in range(pos, len(words) - len(target) + 1):
            if words[start : start + len(target)] == target:
                pos = start + len(target)
                break
        else:
            return False
    return True


def encode(tok, line, items):
    prompt = tok(PROMPT.format(line=line))["input_ids"]
    answer = tok("\n".join(items) + "\n")["input_ids"] + [tok.eos_token_id]
    ids = (prompt + answer)[:MAX_LEN]
    labels = ([-100] * len(prompt) + answer)[:MAX_LEN]
    return {"input_ids": ids, "labels": labels}


def collate(rows, pad):
    n = max(len(r["input_ids"]) for r in rows)
    ids = torch.full((len(rows), n), pad)
    labels = torch.full((len(rows), n), -100)
    mask = torch.zeros((len(rows), n), dtype=torch.long)
    for i, r in enumerate(rows):
        k = len(r["input_ids"])
        ids[i, :k] = torch.tensor(r["input_ids"])
        labels[i, :k] = torch.tensor(r["labels"])
        mask[i, :k] = 1
    return {"input_ids": ids, "labels": labels, "attention_mask": mask}


def write_items(model, tok, line, device):
    ids = tok(PROMPT.format(line=line), return_tensors="pt").to(device)
    with torch.no_grad():
        out = model.generate(**ids, max_new_tokens=96, do_sample=False,
                             eos_token_id=tok.eos_token_id,
                             pad_token_id=tok.eos_token_id)
    text = tok.decode(out[0][ids["input_ids"].shape[1]:], skip_special_tokens=True)
    return [t.strip() for t in text.split("\n") if t.strip()]


def predict(model, tok, text, device, stats):
    items = []
    for line in lines_of(text):
        got = write_items(model, tok, line, device)
        if got and taken_from(line, got):
            items += got
        else:
            stats["rejected"] += 1
            items.append(line)
        stats["lines"] += 1
    return items


def train_loop(model, tok, train, args, device):
    per = args.batch // args.accum
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=0.01)
    steps = args.epochs * ((len(train) + args.batch - 1) // args.batch)
    sched = torch.optim.lr_scheduler.OneCycleLR(
        opt, max_lr=args.lr, total_steps=steps, pct_start=0.05, anneal_strategy="linear"
    )
    scaler = torch.amp.GradScaler(enabled=device == "cuda" and not args.fp32)
    for epoch in range(args.epochs):
        model.train()
        random.shuffle(train)
        start, total = time.time(), 0.0
        for n, i in enumerate(range(0, len(train), args.batch), 1):
            step_loss = 0.0
            for j in range(i, min(i + args.batch, len(train)), per):
                batch = collate(train[j : j + per], tok.eos_token_id)
                with torch.autocast(device, dtype=torch.float16, enabled=device == "cuda" and not args.fp32):
                    loss = model(**{k: v.to(device) for k, v in batch.items()}).loss
                scaler.scale(loss / args.accum).backward()
                step_loss += loss.item() / args.accum
            scaler.unscale_(opt)
            torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
            scaler.step(opt)
            scaler.update()
            sched.step()
            opt.zero_grad()
            total += step_loss
            if n % 200 == 0:
                print(f"  epoch {epoch + 1} step {n}/{steps} loss {total / n:.4f} "
                      f"{time.time() - start:.0f}s", flush=True)
        print(f"epoch {epoch + 1}: loss {total / n:.4f}", flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("model_dir")
    ap.add_argument("data_dir")
    ap.add_argument("out_dir")
    ap.add_argument("hard_cases")
    ap.add_argument("--epochs", type=int, default=1)
    ap.add_argument("--batch", type=int, default=16)
    ap.add_argument("--lr", type=float, default=1e-4)
    ap.add_argument("--limit", type=int, default=0)
    # Small batches added up before each update: the 4 GB card spills into
    # system memory (and slows down many times) at 16 examples at once.
    ap.add_argument("--accum", type=int, default=1)
    ap.add_argument("--skip-train", action="store_true")
    ap.add_argument("--no-ckpt", action="store_true")
    ap.add_argument("--fp32", action="store_true")
    args = ap.parse_args()

    random.seed(1)
    torch.manual_seed(1)
    device = "cuda" if torch.cuda.is_available() else "cpu"
    tok = AutoTokenizer.from_pretrained(args.model_dir)
    model = AutoModelForCausalLM.from_pretrained(args.model_dir).to(device)
    if not args.no_ckpt:
        model.gradient_checkpointing_enable()

    def load(name):
        rows = []
        for line in open(Path(args.data_dir) / f"{name}.jsonl", encoding="utf-8"):
            for words, labels in per_line_examples(json.loads(line)):
                rows.append(encode(tok, " ".join(words), items_from(words, labels)))
        return rows

    train = load("train")
    if args.limit:
        train = train[: args.limit]
    print(f"{len(train)} training lines on {device}", flush=True)
    out = Path(args.out_dir)
    if args.skip_train:
        model = AutoModelForCausalLM.from_pretrained(out).to(device)
        tok = AutoTokenizer.from_pretrained(out)
    else:
        train_loop(model, tok, train, args, device)
        model.save_pretrained(out)
        tok.save_pretrained(out)
    model.eval()
    stats = {"lines": 0, "rejected": 0}
    cases = [json.loads(l) for l in open(args.hard_cases, encoding="utf-8")]
    with open(out / "hard_predictions.jsonl", "w", encoding="utf-8", newline="\n") as f:
        for c in cases:
            f.write(json.dumps({"items": predict(model, tok, c["text"], device, stats)},
                               ensure_ascii=False) + "\n")
    print("check rejected", stats, flush=True)
    json.dump(stats, open(out / "rejections.json", "w"))


if __name__ == "__main__":
    main()
