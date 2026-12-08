# 0013: A small language model on the phone decides where a capture splits

- **Status:** Proposed. The owner picks A or B after PR 1.
- **Date:** 2026-12-08
- **Decided by:** FINUSAM
- **Related:** M11 Language on the phone (v0.11.0); PRD 8.5, 8.6 and 13; E-028 (Join and Split); issues #130, #131, #132; plan [0013](../plans/0013-m11-language-on-the-phone.md)

## Context

The rule splitter from M9 and M10 cuts at "and", commas and task verbs. It
can't tell "Call mom and also I need to tell her about dinner" (one item)
from "Call mom and pay rent" (two). On 410 hand-written hard cases it gets
58.5% of captures exactly right, barely more than never splitting (57.6%).
More rules make some captures better and others worse.

Limits that still hold:

- v1 is fully offline: no `INTERNET` permission and no network calls. A
  model must ship inside the app and run on the phone.
- No telemetry, and the user's text never leaves the phone.
- The target phone is the Samsung Galaxy A15 (8 arm64 cores, 4 to 6 GB of
  memory). The app is installed from the Play Store, so size matters.
- Line breaks and bullets stay exact cuts made by the rules. A model only
  decides within a line, and the user's own Join and Split rules always win.

## How the two models were compared

- **Training data:** `tool/ml/make_split_data.py` writes about 50,000
  seeded, made-up captures (one item, several items, run-ons, lists inside
  one task, headers, Hinglish, capitalised words, phone numbers). They are not
  committed; the script and its seed rebuild them.
- **Hard cases:** `test/fixtures/split_hard_cases.jsonl`, 410 captures
  written by hand, including the owner's own examples. They were used to find
  what the generator was missing, so they are not a fully unseen test.
- **Final set:** 101 further captures written before any tuning, kept
  outside the repo with a checksum, and scored exactly once, at the end, for
  both models. This is the fair score.
- **Scores:** `tool/ml/score_split.py`.
  - **Exact:** every item matches, ignoring case, punctuation and joint words
    ("and", "also", "then") at either end.
  - **Cut F1:** the points where items start, compared as sets.
- **Rules' score:** `tool/ml/split_baseline.dart`, which runs the app's own
  `splitCapture`.

The two candidates:

- **A, a tagger.** all-MiniLM-L6-v2 (22 million weights, Apache-2.0),
  fine-tuned for 3 passes to mark each word as starting an item, continuing
  one, or a joint word left out. `tool/ml/train_tagger.py`. Converted to
  LiteRT (`.tflite`) with `litert-torch` and 8-bit weights,
  `tool/ml/export_tagger.py`. The converted 8-bit file is what was scored.
- **B, a writer.** SmolLM2-135M-Instruct (135 million weights, Apache-2.0),
  fine-tuned for one pass to write a line's items, one per output line.
  `tool/ml/train_writer.py`. A check rejects any answer whose items aren't
  runs of the line's own words in order, and the line then stays whole.
  Converted to GGUF with 8-bit weights for llama.cpp.

## Results

| Splitter | Hard cases exact | Hard cases cut F1 | Final set exact | Final set cut F1 | Size on the phone | Time per capture on the A15 |
|---|---|---|---|---|---|---|
| Never split | 57.6% | 0 | 55.4% | 0 | none | none |
| Rules (today) | 58.5% | 0.59 | 57.4% | 0.58 | none | under 1 ms |
| **A, tagger, 8-bit LiteRT** | **93.7%** | **0.94** | **89.1%** | **0.91** | **23.6 MB** | **14 ms per line** (69 ms to load once) |
| B, writer, 8-bit GGUF on the A15 | 88.5% | 0.90 | not run | not run | 144.8 MB | about 0.3 to 0.7 s per line (0.9 s to load) |
| B, writer, PyTorch on the PC | 89.0% | 0.90 | 84.2% | 0.87 | n/a | n/a |

Notes on the numbers:

- **Where the scores came from:**
  - A's scores come from its converted 8-bit file, run with the LiteRT
    interpreter.
  - B's hard-case score on the A15 comes from llama.cpp's `llama-simple`
    running all 438 lines on the phone. B's final-set score comes from the
    PyTorch model on the PC, because the final set is scored only once.
- **Timing:** measured on a Samsung Galaxy A15 (SM-A155F) with 4 threads, using
  LiteRT's `benchmark_model` (50 runs) and `llama-bench`.
  - A's full-size file takes 24 ms per line and uses 89 MB of memory. The
    8-bit file uses 29 MB.
  - B reads the prompt at 173 tokens per second and writes 67 tokens per
    second, so its time grows with the length of the capture.
- **B's check** rejected 3 of 438 lines on the hard cases (the same on the
  phone) and 1 of 108 on the final set.
- **Nothing was installed:** the test files ran from `/data/local/tmp`, and
  the Sahai app and its data weren't touched.

**What A still gets wrong (final set):** it cuts some "contact someone and
do the related thing" captures in two ("Call the vet | book a slot for the
cat", "Call the gym | cancel the membership"). It leaves run-ons like "Ring
Zainab and renew the domain" and Hinglish "aur" joins as one item, and splits
a few non-tasks ("Maybe | repaint the balcony", "Zainab's flight | lands at
6").

**What B gets wrong that the check can't catch:** it sometimes cuts in the
middle of a noun ("ask him for the investor | list", "the deadline |
moved"). Each piece is still the user's own words, so the check passes it.

## Decision

To be filled in by the owner after PR 1: A or B.

## Alternatives considered

| Option | Pros | Cons | Why not chosen |
|---|---|---|---|
| More rules | No model, tiny, instant | Each new rule breaks other captures; stuck near "never split" | Doesn't reach the goal |
| A, MiniLM tagger (LiteRT) | Best score, 23.6 MB, can't invent words, its sentence vectors can also help placement | Needs the LiteRT runtime and a WordPiece tokenizer in the app | |
| B, SmolLM2 writer (llama.cpp) | Writes items directly; easy to retrain with plain examples | Lower score, 6 times larger, slower, can cut mid-noun, needs a native C++ library | |
| Cloud model | Strongest language understanding | Breaks "v1 is fully offline" and sends the user's text away | Not allowed |

The runtime packages (LiteRT for A, llama.cpp for B) are proposed in PR 2
with their licence, maintenance status and pinned version, for the owner's
approval.

## Consequences

- **PC tools:** the model is trained and converted on the PC with tools in
  `ml-work/` (ignored by git). The app only gets the converted file.
- **Converter notes:**
  - `ai-edge-torch` is now a deprecated shim for `litert-torch` (0.10.0),
    and it only runs on Linux, so conversion runs in WSL.
  - The unpinned JAX it installs (0.12.1) turns GELU into an instruction the
    converter rejects. `export_tagger.py` swaps in the tanh form of GELU,
    written in plain operations; the converted file scores the same.
- **Retraining:** if the generator or hard cases change, the model is
  retrained and both sets re-scored. The final set can't be used again
  without becoming tuning data, so a new one would be written.
- **Reversing it:** the rule splitter stays in the app as the fallback, so
  removing the model returns to today's behaviour.
