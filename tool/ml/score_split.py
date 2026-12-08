"""Scores predicted splits against the hard cases.

Usage: score_split.py cases.jsonl predictions.jsonl [--show N]

predictions.jsonl has one line per case, in the same order: {"items": [...]}.

Two scores:
- exact: the share of captures where every item matches (normalised words).
- cut F1: each capture's cut points (the word index where an item starts,
  ignoring the first) compared as sets; precision, recall and F1 over all.
"""

import json
import re
import sys


def words(text):
    return [w for w in (re.sub(r"[^0-9a-z]", "", t.lower()) for t in text.split()) if w]


JOINTS = {"and", "also", "oh", "then", "plus", "so", "aur"}


def item_words(item):
    """An item's words without joint words at either end: "Also, pay the
    maid" and "pay the maid" are the same item."""
    w = words(item)
    while w and w[0] in JOINTS:
        w = w[1:]
    while w and w[-1] in JOINTS:
        w = w[:-1]
    return w


def cuts(capture_words, items):
    """Word indices in the capture where items 2..n start."""
    found, pos = set(), 0
    for i, item in enumerate(items):
        target = item_words(item)
        if not target:
            continue
        for start in range(pos, len(capture_words) - len(target) + 1):
            if capture_words[start : start + len(target)] == target:
                if i > 0:
                    found.add(start)
                pos = start + len(target)
                break
    return found


def main(cases_path, preds_path, show=0):
    cases = [json.loads(l) for l in open(cases_path, encoding="utf-8")]
    preds = [json.loads(l) for l in open(preds_path, encoding="utf-8")]
    assert len(cases) == len(preds), (len(cases), len(preds))
    exact = tp = fp = fn = 0
    misses = []
    for case, pred in zip(cases, preds):
        want = [w for w in (item_words(i) for i in case["items"]) if w]
        got = [w for w in (item_words(i) for i in pred["items"]) if w]
        if want == got:
            exact += 1
        else:
            misses.append((case["text"], case["items"], pred["items"]))
        cw = words(case["text"])
        a, b = cuts(cw, case["items"]), cuts(cw, pred["items"])
        tp += len(a & b)
        fp += len(b - a)
        fn += len(a - b)
    p = tp / (tp + fp) if tp + fp else 1.0
    r = tp / (tp + fn) if tp + fn else 1.0
    f1 = 2 * p * r / (p + r) if p + r else 0.0
    result = {
        "cases": len(cases),
        "exact": round(exact / len(cases), 4),
        "cut_precision": round(p, 4),
        "cut_recall": round(r, 4),
        "cut_f1": round(f1, 4),
    }
    print(json.dumps(result))
    for text, want, got in misses[:show]:
        print(f"  {text!r}\n    want {want}\n    got  {got}")
    return result


if __name__ == "__main__":
    show = int(sys.argv[sys.argv.index("--show") + 1]) if "--show" in sys.argv else 0
    main(sys.argv[1], sys.argv[2], show)
