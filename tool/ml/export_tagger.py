"""Converts model A to LiteRT (.tflite) and scores the converted file.

Runs on Linux (WSL): LiteRT has no Windows build. Writes two files:
- tagger_fp32.tflite, the plain conversion;
- tagger_int8.tflite, weights in 8 bits (dynamic range), the one that ships
  if it scores as well.
Each is scored on the hard cases with the LiteRT interpreter, because the
converted file is what runs on the phone.

Usage: export_tagger.py TAGGER_DIR OUT_DIR HARD_CASES
"""

import json
import sys
from pathlib import Path

import numpy as np
import torch
from transformers import AutoModelForTokenClassification, AutoTokenizer

sys.path.insert(0, str(Path(__file__).parent))
from split_lines import items_from, lines_of  # noqa: E402

SEQ = 64
LABELS = ["O", "B", "I"]


class TanhGelu(torch.nn.Module):
    def forward(self, x):
        return 0.5 * x * (1.0 + torch.tanh(0.7978845608 * (x + 0.044715 * x * x * x)))


class Tagger(torch.nn.Module):
    def __init__(self, model):
        super().__init__()
        self.model = model

    def forward(self, input_ids, attention_mask):
        return self.model(input_ids=input_ids, attention_mask=attention_mask).logits


def tokens(tok, words):
    enc = tok(words, is_split_into_words=True, truncation=True, max_length=SEQ,
              padding="max_length")
    return (np.array([enc["input_ids"]], dtype=np.int32),
            np.array([enc["attention_mask"]], dtype=np.int32), enc.word_ids())


def score_file(path, tok, cases):
    from ai_edge_litert.interpreter import Interpreter

    it = Interpreter(model_path=str(path))
    it.allocate_tensors()
    ins = sorted(it.get_input_details(), key=lambda d: d["index"])
    out = it.get_output_details()[0]
    preds = []
    for case in cases:
        items = []
        for line in lines_of(case["text"]):
            words = line.split()
            ids, mask, word_ids = tokens(tok, words)
            for d, value in zip(ins, (ids, mask)):
                it.set_tensor(d["index"], value.astype(d["dtype"]))
            it.invoke()
            pred = it.get_tensor(out["index"])[0].argmax(-1)
            labels, prev = ["O"] * len(words), None
            for pos, wid in enumerate(word_ids):
                if wid is not None and wid != prev:
                    labels[wid] = LABELS[int(pred[pos])]
                prev = wid
            items += items_from(words, labels) or [line]
        preds.append({"items": items})
    return preds


def main(tagger_dir, out_dir, hard_cases):
    # ai-edge-torch was renamed litert-torch; the old name only re-exports it.
    import litert_torch as ai_edge_torch

    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    tok = AutoTokenizer.from_pretrained(tagger_dir)
    model = AutoModelForTokenClassification.from_pretrained(
        tagger_dir, attn_implementation="eager").eval()
    # GELU is lowered through JAX, whose newer releases emit an op (fma) this
    # converter can't target. The tanh form, written in plain ops, converts
    # natively and differs by about 0.001; the converted file is scored
    # below, so any cost shows up.
    for layer in model.bert.encoder.layer:
        layer.intermediate.intermediate_act_fn = TanhGelu()
    sample = (torch.zeros((1, SEQ), dtype=torch.int32),
              torch.ones((1, SEQ), dtype=torch.int32))
    module = Tagger(model).eval()

    fp32 = ai_edge_torch.convert(module, sample)
    fp32.export(str(out / "tagger_fp32.tflite"))

    try:
        from litert_torch.generative.quantize import quant_recipes

        int8 = ai_edge_torch.convert(
            module, sample, quant_config=quant_recipes.full_dynamic_recipe())
        int8.export(str(out / "tagger_int8.tflite"))
    except Exception as e:  # the recipe is meant for generative models
        print("recipe failed, using ai-edge-quantizer:", type(e).__name__, e)
        from ai_edge_quantizer import quantizer, recipe

        qt = quantizer.Quantizer(str(out / "tagger_fp32.tflite"))
        qt.load_quantization_recipe(recipe.dynamic_wi8_afp32())
        qt.quantize().export_model(str(out / "tagger_int8.tflite"), overwrite=True)

    cases = [json.loads(l) for l in open(hard_cases, encoding="utf-8")]
    for name in ("tagger_fp32", "tagger_int8"):
        preds = score_file(out / f"{name}.tflite", tok, cases)
        with open(out / f"{name}_predictions.jsonl", "w", encoding="utf-8") as f:
            for p in preds:
                f.write(json.dumps(p, ensure_ascii=False) + "\n")
        size = (out / f"{name}.tflite").stat().st_size / 1e6
        print(f"{name}: {size:.1f} MB", flush=True)


if __name__ == "__main__":
    main(*sys.argv[1:4])
