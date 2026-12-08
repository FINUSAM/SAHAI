# 0012: Connections steer Smart capture; speech uses Android's on-device recogniser with Sahai's own fixes

- **Status:** Accepted
- **Date:** 2026-12-08
- **Decided by:** FINUSAM
- **Related:** M10, PRD 3, 8.5, 8.6, 9, 10, 13, [E-024 to E-026](../PRD_Edits.md), issues #124 to #126, decision record [0011](0011-smart-capture-own-model.md)

## Context

- **People belong to several places.** The owner wants Sahai to know them: "Sameer is father, and Sameer is connected to Family as well as Business › Investor". M9's keyword rules send a word to exactly one place, and re-point it when the user files the word somewhere else, so a person in two parts of life flips between them.
- **The owner wants to speak captures.** Recognisers mishear the same names and acronyms the same way every time ("SIO" for "SEO").
- **The fixed constraints apply:** no `INTERNET` permission, no data off the phone, no new package without approval, and everything learned must be editable and undoable.

## Decision

1. **Connections are a soft signal, not a rule.**
   - Text that names a connection adds a fixed boost (0.35) to the score of each place it is linked to. The usual three stages then run as before.
   - With one place, the boost makes that place confident. With two, the other words choose: "Q3 numbers" leans to Investor relations, "birthday dinner" to Family.
   - A keyword rule for the name of a connection with two or more places is skipped, so the connection decides.
   - The card says which connection steered it.
2. **Connections are learned from what is filed.**
   - A capitalised name that isn't the first word, a month, a verb or a place name becomes a learned connection linked to where the item went. A known connection gains the new place.
   - The correction that taught it is recorded, so the card's Undo removes it.
   - A name the user deleted isn't learned again.
   - Anything the user edits becomes theirs, and Forget keeps it.
3. **Speech uses `SpeechRecognizer.createOnDeviceSpeechRecognizer` (Android 12 and later) only,** through a small Kotlin channel in `MainActivity`.
   - It is never the default recogniser, which may send audio to a server.
   - Where no on-device recogniser exists, the microphone isn't offered.
   - `RECORD_AUDIO` is the one new permission, approved by the owner (E-026).
4. **Speech fixes are Sahai's own, in plain Dart.**
   - Fixes are applied as whole words, ignoring case and allowing letters spoken apart ("S I O").
   - Learning compares the dictated text with what was saved (a word-level longest-common-subsequence diff). Swapped runs of one to three words become fixes only when they sound alike: the same letters, or an edit distance within 40% of the length.
   - Rewrites, additions and removals teach nothing.
5. **Join and Split on cards are rules on top of the splitter** (E-028, added 2026-12-08).
   - A join keeps two lead words together ("call … tell …"); a split starts a new item at a word after a joint, or cuts exact words where the user tapped. The newest decision wins.
   - They are rule kinds in `capture_rules` with no place, so the schema stays at 5.
   - The built-in split rules stay until M11's on-phone language model replaces them; the user's joins and splits stay on top of it.

## Alternatives considered

| Option | Pros | Cons | Why not chosen |
|---|---|---|---|
| Connections as hard rules (a name always goes to its places) | Predictable | One name with two places still needs a tie-break, and a name in an unrelated item would be forced into the wrong place | The boost lets the rest of the text win when it clearly points elsewhere |
| Only manual connections | Nothing surprising appears | The owner asked for Sahai to learn them | Learned ones are labelled, undoable and forgettable |
| `speech_to_text` package (BSD-3, maintained) | Ready-made | A new dependency; its offline flag only *prefers* offline, so audio could still go to a server | Our ~150 lines of Kotlin pin the on-device recogniser |
| Vosk or Whisper on the phone | Fully ours | Large model files (40 MB to 150 MB+), new native packages, slower | Android's on-device recogniser is already on the phone |
| The keyboard's microphone only | No permission | Sahai can't see what was dictated, so it can't fix or learn | Kept as is: typing with the keyboard's microphone still works |

## Consequences

- **Easier:** one person can belong to several places, and dictating stops repeating the same mistakes.
- **Harder:**
  - Speech depends on the phone's on-device recogniser (Android System Intelligence on Pixel and Samsung). Phones without it don't get the microphone.
  - Capitalised words that aren't people (a brand, a city) may be learned as connections. They are labelled "learned" and can be deleted with Undo.
- **Reversal:** turning a connection off, or deleting it, restores M9's behaviour. The microphone can be removed without touching the data. The tables are additive (schema 5).
