"""Model A: all-MiniLM-L6-v2 fine-tuned as a per-word tagger (B, I, O).

B starts an item, I continues it, O is a joint word left out ("and", "also").
The whole model is trained; each word is labelled on its first sub-word.

Usage: train_tagger.py MODEL_DIR DATA_DIR OUT_DIR HARD_CASES [--epochs N]
"""

import argparse
import json
import random
import sys
import time
from pathlib import Path

import torch
from transformers import AutoModelForTokenClassification, AutoTokenizer

sys.path.insert(0, str(Path(__file__).parent))
from split_lines import items_from, lines_of, per_line_examples  # noqa: E402

LABELS = ["O", "B", "I"]
MAX_LEN = 64


def encode(tok, words, labels=None):
    enc = tok(words, is_split_into_words=True, truncation=True, max_length=MAX_LEN)
    if labels is None:
        return enc
    ids, prev = [], None
    for wid in enc.word_ids():
        if wid is None or wid == prev:
            ids.append(-100)
        else:
            ids.append(LABELS.index(labels[wid]))
        prev = wid
    enc["labels"] = ids
    return enc


def batches(rows, size, tok, shuffle):
    if shuffle:
        random.shuffle(rows)
    for i in range(0, len(rows), size):
        part = rows[i : i + size]
        # tok.pad doesn't pad labels, so pad them here with -100 (ignored).
        n = max(len(r["input_ids"]) for r in part)
        labels = [r["labels"] + [-100] * (n - len(r["labels"])) for r in part]
        batch = tok.pad([{k: v for k, v in r.items() if k != "labels"} for r in part],
                        return_tensors="pt")
        batch["labels"] = torch.tensor(labels)
        yield batch


def predict_line(model, tok, words, device):
    enc = encode(tok, words)
    with torch.no_grad():
        out = model(**{k: torch.tensor([v]).to(device) for k, v in enc.items()})
    pred = out.logits[0].argmax(-1).tolist()
    labels, prev = ["O"] * len(words), None
    for pos, wid in enumerate(enc.word_ids()):
        if wid is not None and wid != prev:
            labels[wid] = LABELS[pred[pos]]
        prev = wid
    return labels


def predict(model, tok, text, device):
    items = []
    for line in lines_of(text):
        words = line.split()
        items += items_from(words, predict_line(model, tok, words, device)) or [line]
    return items


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("model_dir")
    ap.add_argument("data_dir")
    ap.add_argument("out_dir")
    ap.add_argument("hard_cases")
    ap.add_argument("--epochs", type=int, default=3)
    ap.add_argument("--batch", type=int, default=32)
    ap.add_argument("--lr", type=float, default=5e-5)
    args = ap.parse_args()

    random.seed(1)
    torch.manual_seed(1)
    device = "cuda" if torch.cuda.is_available() else "cpu"
    tok = AutoTokenizer.from_pretrained(args.model_dir)
    model = AutoModelForTokenClassification.from_pretrained(
        args.model_dir,
        num_labels=len(LABELS),
        id2label=dict(enumerate(LABELS)),
        label2id={l: i for i, l in enumerate(LABELS)},
    ).to(device)

    def load(name):
        rows = []
        for line in open(Path(args.data_dir) / f"{name}.jsonl", encoding="utf-8"):
            for words, labels in per_line_examples(json.loads(line)):
                rows.append(encode(tok, words, labels))
        return rows

    train, dev = load("train"), load("dev")
    print(f"{len(train)} training lines, {len(dev)} dev lines, on {device}", flush=True)

    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=0.01)
    steps = args.epochs * ((len(train) + args.batch - 1) // args.batch)
    sched = torch.optim.lr_scheduler.OneCycleLR(
        opt, max_lr=args.lr, total_steps=steps, pct_start=0.1, anneal_strategy="linear"
    )
    for epoch in range(args.epochs):
        model.train()
        start, total = time.time(), 0.0
        for n, batch in enumerate(batches(train, args.batch, tok, True), 1):
            loss = model(**{k: v.to(device) for k, v in batch.items()}).loss
            loss.backward()
            torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
            opt.step()
            sched.step()
            opt.zero_grad()
            total += loss.item()
            if n % 300 == 0:
                print(f"  epoch {epoch + 1} step {n} loss {total / n:.4f}", flush=True)
        model.eval()
        right = count = 0
        with torch.no_grad():
            for batch in batches(dev, 64, tok, False):
                batch = {k: v.to(device) for k, v in batch.items()}
                pred = model(**batch).logits.argmax(-1)
                mask = batch["labels"] != -100
                right += (pred[mask] == batch["labels"][mask]).sum().item()
                count += mask.sum().item()
        print(f"epoch {epoch + 1}: loss {total / n:.4f}, dev word accuracy "
              f"{right / count:.4f}, {time.time() - start:.0f}s", flush=True)

    out = Path(args.out_dir)
    model.save_pretrained(out)
    tok.save_pretrained(out)
    cases = [json.loads(l) for l in open(args.hard_cases, encoding="utf-8")]
    with open(out / "hard_predictions.jsonl", "w", encoding="utf-8", newline="\n") as f:
        for c in cases:
            f.write(json.dumps({"items": predict(model, tok, c["text"], device)},
                               ensure_ascii=False) + "\n")
    print("saved", out)


if __name__ == "__main__":
    main()
