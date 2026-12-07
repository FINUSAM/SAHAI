# 0011: Smart capture uses Sahai's own learner on the phone, in plain Dart

- **Status:** Accepted
- **Date:** 2026-12-07
- **Decided by:** FINUSAM
- **Related:** M9 Smart capture, PRD 8.5, 9, 11, 13, E-020 to E-023, AT-134 onward, plan [0011](../plans/0011-m9-smart-capture.md)

## Context

The owner wants Sahai to start empty and build the tree from what the user types:

- it proposes domain → project → task for each thought;
- the user accepts or fixes each proposal;
- every fix teaches it how that person organises.

PRD 11 planned this as Phase 2 "AI parsing" through the user's own OpenAI, Anthropic or Groq key. That needs the internet, which breaks v1's first rule, and sends the user's words to a provider. The owner asked instead for "our own model", because the task is narrow: split a thought into items, then relate each one to what's already in the tree.

## Decision

Sahai's own placement engine, written in plain Dart, runs on the phone with no network, no new package and no model file (`lib/engine/suggest/`). It does three jobs.

1. **Split** (`splitter.dart`). Rules cut a brain dump into items: lines, bullets, numbers, `;`, "and then", "also", and a comma or "and" before a task verb.
2. **Place**, in three stages, each able to say "new" (`placer.dart`):
   - **Layer 1, the user's rules** (`capture_rules`). A keyword sends text containing it to a node. An alias says a suggested new name means an existing node under the same parent. Both point at nodes by id, so renames and moves keep them working, and rules for deleted nodes are ignored.
   - **Layer 2, the user's own model** (`learner.dart`).
     - Every domain, project, stream and open task has a TF-IDF word profile. TF-IDF weights a word by how rare it is, so "Aslam" counts for more than "email".
     - Each profile is built from the node's title, the titles under it, and every past input filed there.
     - A new input is scored against every profile, plus a vote from the 5 most similar past corrections (the few-shot memory).
     - The model is rebuilt from the database whenever it's needed, which takes milliseconds, so each fix teaches it at once.
     - Word rarity is counted across domains, projects and streams only. Counting every task would make a word that runs through one project look common, when it's exactly what tells that project apart.
   - **Cold start.** Five starter domains (Work, Personal, Family, Health, Money), each with word lists and synonyms. They're only hints until accepted. An existing domain with a starter's name or synonym is used instead of making a near-duplicate.
   - **The stages:**
     - **Domain.** A keyword rule, a domain named in the text, the best score, a starter hint, or the most used domain. On an empty tree with no hint, "Personal".
     - **Project or stream.** One named in the text; the project an "about X" or "for X" phrase names; the best score; a new project from that phrase; or the domain's best stream, otherwise a new "To do" stream.
     - **Parent.** A task the input clearly belongs to makes it a subtask. A near-identical title is flagged as a likely duplicate.
3. **Learn** (`suggest_actions.dart`).
   - Every accept, fix, dismiss and Undo is a row in `corrections`.
   - Moving an item to another domain or project turns a distinctive word in it into a keyword rule: a capitalised name that doesn't start the sentence, or a long word never seen.
   - Renaming a suggested new place, or picking an existing one instead, records an alias.
   - **Trust per domain** is the share of the last 20 placements accepted unchanged. At 90% or more over at least 10, Sahai files on its own with Undo. It does this only when every level already exists and no duplicate is likely, and a Settings switch turns it off.

Applying a suggestion is one transaction: the new levels top-down, the item (with its `converted` event), the correction, any rule learned and a `suggestion_*` event. The events carry ids and field names, never text (E-023).

## Alternatives considered

| Option | Pros | Cons | Why not chosen |
|---|---|---|---|
| BYOK cloud model (PRD 11) | Understands any wording on day one | Needs `INTERNET`; sends the user's words to a provider; every user needs a key | Breaks v1's offline rule; owner asked for our own model |
| Fine-tuned small sentence model on the phone (TensorFlow Lite, MiniLM class, about 25 MB) | Knows that "dentist" goes with Health without a word list | New package (`tflite_flutter`) and about 25 MB more; training tools on a PC; can't be trained on real users' data because it ships to everyone | Kept as the next step if the accuracy report shows a need |
| Small chat-style model on the phone (0.5 to 1 billion parameters) | Could also write project names | 300 MB to 1 GB; seconds per answer on mid-range phones; over Play's download size unless downloaded separately, which needs the internet | Too big and slow for v1 |
| Training a model from scratch | Fully ours | Needs millions of examples, with nothing gained over the options above | Not worth it |

## Consequences

- **The rules stay true.** Sahai stays fully offline, with no new permission or package, and the privacy policy stays true. It gains one section, saying Sahai learns from your choices on the phone.
- **Words the lists don't know need a fix first.** Cold start knows only its starter word lists, so "dentist" works but an unlisted word won't until the user files something like it once.
- **Measured accuracy.** On the made-up fixture (`test/fixtures/suggest_cases.json`), when this landed:
  - an existing tree: 91% of first guesses picked the right domain, and 88% the right domain and project or stream;
  - an empty tree: 100% picked the right starter domain.

  The test keeps those as floors. Real accuracy is measured on the owner's own captures with `tool/suggest_eval.dart`, on a file kept out of the repo.
- **Data kept on the phone.** Corrections keep the input text, like captures do, and Android's own backup covers them. "Forget what Sahai learned" soft-deletes the corrections and learned rules, and keeps the rules the user wrote.
- **Reversible.** The tables can stay unused, and the cards can go back to the manual "Create from capture" flow, which stays as a fallback.
