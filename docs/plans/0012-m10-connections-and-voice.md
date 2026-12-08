# M10 People, connections and voice

- **Status:** In progress.
- **Approved by:** FINUSAM on 2026-12-08: "go with the bug fixes, connections… also use the android STT with it and fixing of STT errors like SEO vs SIO… go for these things now. all these decisions should be able to undo and edit and it also needs to be learnt by SAHAI". This covered:
  - PRD_Edits E-024 to E-026, including the `RECORD_AUDIO` permission;
  - no separate wireframes, as for M9;
  - Claude merging each PR into `dev` once CI is green, in one stretch.
- **Bug fix first:** #123, Undo on a suggestion card left "1 item made" (found on the Samsung).
- **Issues:** #124, #125, #126. Milestone "M10 People, connections and voice (v0.10.0)".
- **Branches:** `feat/m10-connections-engine`, `feat/m10-connections-screen`, `feat/m10-voice-capture`.
- **PRD sections:** 3, 8.5, 8.6, 9, 10, 13, 16, with [E-024 to E-026](../PRD_Edits.md#e-024-milestone-m10-people-connections-and-voice-connections-steer-smart-capture)
- **Decision record:** [0012](../decisions/0012-connections-and-on-device-speech.md)
- **Acceptance tests:** AT-145 to AT-150

## The idea

- **Connections.** Sahai knows people (or any name) and the places they belong to: "Sameer · father → Family, Business › Investor relations". Naming them in a capture makes their places likelier, and the other words choose between them. Sahai learns names and places from what you file, and you can add, edit, switch off or delete any of it, with Undo.
- **Voice.** A microphone on the Capture tab uses Android's on-device speech recogniser. Audio never leaves the phone.
- **Speech fixes.** "S I O" → "SEO": fixes are made as text arrives, each with Undo. Editing dictated text teaches new fixes, with Undo. Every fix can be edited.

Everything stays Sahai's own code in plain Dart and Kotlin: no new package, no network, no model file.

## Checklist

**PR 1: engine, schema 5, actions**

1. [x] `lib/engine/suggest/connections.dart`: connections, relation words ("dad" is a father), names worth remembering; connections steer the model's scores, and a two-place connection overrides a one-place keyword rule
2. [x] `lib/engine/speech/speech_fixes.dart`: apply fixes (whole words, letters spoken apart), learn fixes from an edit (only words that sound alike)
3. [x] Schema 5 (additions only): `connections`, `connection_places`, `speech_fixes`, with migration tests
4. [x] `ConnectionActions`, `SpeechFixActions`; Smart capture learns connections when an item is filed, Undo takes them back, Forget clears learned ones
5. [x] Unit, database and migration tests; decision record 0012
6. [x] Checks, PR, CI green, merged (#127)

**PR 2: the screens**

7. [x] What Sahai has learned: "People and connections" (add, edit name, what they are, other names, places; switch off; delete with Undo) and "Speech fixes" (add, edit, switch off, delete with Undo)
8. [x] Suggestion card: "Because of Sameer", and the person's places first in the picker
8a. [x] Added by the owner's "Proceed" on 2026-12-08: "Join with the one above" and "Split into two…" on the cards, learned as join and split rules with Undo, listed under "How captures are split" (E-028, AT-151, AT-152)
9. [x] Widget tests at the largest text size, with TalkBack labels
10. [x] Checks, PR, CI green, merged (#128)

**PR 3: voice, docs, release**

11. [x] Kotlin speech channel on the on-device recogniser, `RECORD_AUDIO`, the hints
12. [x] Microphone on the Capture tab: listening, fixes made with Undo, fixes learned on Save with Undo
13. [x] Privacy policy, test sheet rows AT-145 to AT-152, tech plan, README, CHANGELOG, version 0.10.0
14. [ ] Checks, PR, CI green, merged
15. [ ] Install on the Samsung, screenshots, speech checked on the phone
