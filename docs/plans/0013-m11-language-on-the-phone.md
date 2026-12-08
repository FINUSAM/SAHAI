# M11 Language on the phone

- **Status:** In progress.
- **Approved by:** FINUSAM on 2026-12-08. They asked "how about an slm that we train using a lot of wide veriety of things to give it splitting? is that possible?", answered "Yes, compare both", then "Proceed" to this checklist. This covered:
  - PC-only tools in `ml-work/` (ignored by git): Python 3.12 via `uv`, PyTorch, `transformers`, `ai-edge-torch` and llama.cpp's converter;
  - the downloads: all-MiniLM-L6-v2 and SmolLM2-135M-Instruct (both Apache-2.0), llama.cpp source (MIT), and LiteRT's Android benchmark tool;
  - Claude merging each PR into `dev` once CI is green. The one stop is after PR 1, where the owner picks the model.
- **Why:** the rule splitter can't tell "Call mom and also I need to tell her about dinner" (one item) from "Call mom and pay rent" (two). On the hand-written hard cases it gets 57.6% of captures right, the same as never splitting.
- **Issues:** #130, #131, #132. Milestone "M11 Language on the phone (v0.11.0)".
- **Branches:** `feat/m11-split-data`, `feat/m11-on-phone-model`, `feat/m11-learning-and-docs`.
- **PRD sections:** 8.5 and 8.6 (capture and Smart capture), 13 (privacy), with E-027 to come and [E-028](../PRD_Edits.md) (Join and Split).
- **Decision record:** [0013](../decisions/0013-on-phone-language-model.md)
- **Acceptance tests:** AT-153 onward.

## The idea

A small language model, trained on the PC and shipped inside the app, decides where a capture splits. Two candidates are compared on the same hard cases:

- **A, a tagger.** all-MiniLM-L6-v2 (about 22 million weights), fine-tuned to mark each word as starting an item, continuing one, or a joint word left out ("and", "also"). About 27 MB on the phone. Its sentence vectors can also help placement.
- **B, a writer.** SmolLM2-135M-Instruct, fine-tuned to write a capture's items. A check rejects any item that isn't a run of the user's own words, and the rules take over. About 140 MB on the phone.

Line breaks and bullets stay exact cuts made by the rules; the model decides within a line. The user's Join and Split rules always win over the model. Everything runs on the phone: no network, and nothing is sent.

If neither model beats the rules, Claude tells the owner instead of shipping it.

## Checklist

**Setup**

1. [x] This plan, a GitHub milestone, and one issue per PR
2. [x] `ml-work/` in `.gitignore`
3. [x] PC tools in `ml-work/.venv`
4. [x] Downloads, each in its own folder and treated as untrusted

**PR 1 `feat/m11-split-data`: data and comparison (no app change)**

5. [x] `tool/ml/make_split_data.py`: about 50,000 seeded examples (not committed)
6. [x] `test/fixtures/split_hard_cases.jsonl`: about 400 hand-written hard cases, never used for training
7. [x] `tool/ml/split_baseline.dart` and the scorer: the rules' score on the hard cases
8. [x] Train A and B on the GTX 1650
9. [x] Compare exact captures, the split-point score, size and time on the Galaxy A15; results in the PR and decision 0013
10. [ ] Checks, PR, CI green, merged
11. [ ] ⏸ **Stop and report. The owner picks A or B.**

**PR 2 `feat/m11-on-phone-model`: the model in the app**

12. [ ] The winner's runtime (LiteRT for A, llama.cpp for B) through the Kotlin channel, pinned; the model as an asset (Git LFS if over 100 MB)
13. [ ] The splitter calls the model, falls back to the rules, and Join and Split rules stay on top
14. [ ] Placement meaning from A's vectors (A ships in both cases)
15. [ ] Golden tokenizer tests; existing tests pass (if the model disagrees with an existing test, stop and ask)
16. [ ] Checks, PR, CI green, merged

**PR 3 `feat/m11-learning-and-docs`: learning and docs**

17. [ ] Join and Split corrections teach the model (A: top layer rebuilt from the shipped weights plus corrections; B: overrides), with Undo and Forget
18. [ ] PRD_Edits E-027, licence notices, privacy line, test sheet AT-153 onward, tech plan, README, CHANGELOG, CLAUDE.md status, version 0.11.0
19. [ ] Checks, PR, CI green, merged
20. [ ] Install on the Samsung with `adb install -r`; screenshots of "Call mom and also I need to tell her about dinner" (typed both ways) and "Call mom and pay rent"
