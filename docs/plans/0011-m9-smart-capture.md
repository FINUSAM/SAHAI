# M9 Smart capture

- **Status:** Done on `dev`. The owner checks it on the phone; the release comes after.
- **Approved by:** FINUSAM on 2026-12-07, as one approval for the whole milestone, done in one stretch. This covered:
  - PRD_Edits E-020 to E-023;
  - waiving wireframes for M9;
  - Claude merging each PR into `dev` once CI is green.
- **Branches and PRs:**
  - `feat/m9-suggest-engine` (#120);
  - `feat/m9-suggestion-cards` (#121);
  - `feat/m9-cold-start-and-docs` (this PR).
- **Issues:** #117, #118, #119. Milestone "M9 Smart capture (v0.9.0)".
- **PRD sections:** 8.1, 8.5, 8.6, 9, 10, 11, 16, with [E-020 to E-023](../PRD_Edits.md#e-020-milestone-m9-smart-capture-comes-before-the-play-release)
- **Decision record:** [0011](../decisions/0011-smart-capture-own-model.md)
- **Acceptance tests:** AT-134 to AT-144

## The idea

Sahai starts empty and builds the tree from what the user types:

- it proposes domain → project or stream → parent task for each thought;
- the user accepts it, or taps a chip to change it;
- each fix teaches it.

The model is Sahai's own, in plain Dart on the phone. It needs no network, no new package and no model file. Decision record 0011 says why, and tech plan 4.8 says how.

## Checklist

**PR 1: engine, schema 4, actions** (#120)

1. [x] `lib/engine/suggest/`: text and stems, splitter, TF-IDF learner with a 5-nearest vote, starter domains, the 3-stage placer with New at each level, the duplicate check, trust per domain
2. [x] Schema 4 (additions only): `corrections`, `capture_rules`, `settings.auto_file`, with migration tests from v1 and v3
3. [x] `SuggestActions`: apply in one transaction, dismiss, Undo, auto-file, rules, Forget. Events hold ids only
4. [x] Unit, database and accuracy-fixture tests; decision record 0011
5. [x] Checks (analyze, format, full tests, release APK, network permission), PR, CI green, merged

**PR 2: the screens** (#121)

6. [x] Suggestion cards under each capture: chips with the dashed New style, the level picker, Accept, Dismiss, Rename, Accept all, Skip it, each with Undo
7. [x] Filing on its own after Save, with a snackbar and Undo
8. [x] Settings › What Sahai has learned: the switch, trust, rules, Forget
9. [x] Widget and accessibility tests at twice the text size
10. [x] Checks, PR, CI green, merged

**PR 3: the start, privacy and docs** (this PR)

11. [x] Onboarding: "Tell Sahai what's on your mind" on Welcome, with the four steps kept as "Set it up step by step"
12. [x] Privacy policy: a Smart capture section; version 0.9.0
13. [x] `tool/suggest_eval.dart`, with `private/` ignored by git
14. [x] AT-134 to AT-144 in the test sheet with an M9 summary line; the test matrix regenerated
15. [x] PRD_Edits E-020 to E-023; tech plan 4.8; README; CHANGELOG; the `CLAUDE.md` status line; this plan; version 0.9.0+9
16. [x] Checks, PR, CI green, merged

**GitHub**

17. [x] Milestone and issues #117 to #119, ticked as work landed. M8's Play issues (#60 to #63) have a comment saying they now follow M9. #116 stays open.

## Changes to the plan

- 2026-12-07: **Renumbered tests.** PR 1 named its tests AT-125 to AT-130, but the sheet already used AT-125 to AT-133 for M7. M9's tests are renumbered from AT-134, and PR 2 renamed them. A record of what happened, not a change of scope.
- 2026-12-07: **A bug fix in PR 2.** drift shares one stream between queries with the same SQL text, so the rules, trust and handled-piece watchers rode on the tree's `SELECT 1` stream and didn't refresh. PR 2 gave each its own SQL and added a test that failed first. Fixing it was within the plan.
- 2026-12-07: **Cards don't repeat a one-piece capture.** A card that's the only piece of its capture, and says the same, doesn't repeat the text. A design detail within the plan.

## Notes for whoever picks this up

- **Not checked on a phone.** No phone was connected during the stretch, so AT-134 to AT-143 have only been checked by widget tests. To check on the Samsung A15 with `adb install -r` of the release build:
  - the cards and dashed chips in light and dark mode;
  - TalkBack on the chips;
  - the Undo snackbar after filing on its own;
  - the onboarding start.
- **Accuracy on the made-up fixture:** 91% domain and 88% domain-and-project on an existing tree, and 100% of starter domains on an empty tree. The misses are words the starter lists don't know ("dry cleaning", "library books", "10k", "travel expenses", "running shoes"). They place correctly once the user has fixed one like them.
- **Real accuracy is unknown** until the owner runs `dart run tool/suggest_eval.dart private/<file>.csv` on their own captures. If it's low for words never seen, decision record 0011 keeps a TensorFlow Lite sentence model as the next step, which needs a new package and the owner's approval.
- **Filing on its own** happens only for captures saved in the app. Captures from the widget or the share sheet always wait as cards.
