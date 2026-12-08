# Sahai v1: Technical plan

- **Status:** Approved by the owner (2026-10-30). Decision records 0001–0005 accepted.
- **Written:** 2026-10-30
- **Covers:** v1 (Android), milestones M1 to M8
- **Sources:** [`docs/PRD.md`](../PRD.md), [`docs/PRD_Edits.md`](../PRD_Edits.md), [`docs/tests/Sahai_Acceptance_Tests_v1.xlsx`](../tests/) (AT-001 to AT-124)
- **Related:** [test matrix](test-matrix.md), decision records [0001](../decisions/0001-architecture-and-engine.md) to [0005](../decisions/0005-notifications.md)

This plan says **how** v1 will be built. The PRD says **what** it does, and where the two seem to disagree, the PRD (with `PRD_Edits.md`) wins. Nothing here is built yet. Packages covered by the accepted decision records 0001–0005 are approved. The others in §12 (`uuid`, `intl`, `flutter_lints`, and the M6 packages) are approved when they're proposed in their milestone's checklist. Each package is added only in the milestone that needs it.

---

## 1. Constraints that shape everything

| Constraint | Where it comes from | What it means for the code |
|---|---|---|
| Fully offline, no `INTERNET` permission | PRD 3, 13 | No network packages. The release manifest is checked automatically for network permissions (section 9). |
| No analytics, telemetry or crash reporting | PRD 3, 14 | No SDKs of that kind, ever, in v1. |
| Data stays on the device | PRD 3 | One SQLite file. The only off-device copy is Android Auto Backup. |
| Summary is computed, never stored | PRD 6, 10 | The visibility engine is a pure function of the tree and the time. |
| Everything reversible, multi-step writes atomic | PRD 7, 13 | Every user action is one database transaction, including its log event. |
| Fast with 10,000 items | PRD 13 | Recompute < 50 ms, cold start < 2 s. Benchmarked early (M2), not just in M7. |
| Time correctness | PRD 3, 7, 13 | Store UTC; due dates are local calendar dates; a fake clock is used in every time test. |
| Sync-ready | PRD 3 | UUID keys, `updated_at` on every row, soft deletes only. |

---

## 2. Toolchain

| Tool | Version | Notes |
|---|---|---|
| Flutter | **3.47.3** (stable) | Installed on the owner's machine. Pinned: upgrading Flutter is its own PR. |
| Dart | 3.13.3 | Comes with Flutter. |
| JDK | 17 or newer | Android Studio's bundled JDK is fine. `flutter doctor` confirms. |
| Android SDK | Platform 36, build tools | Through Android Studio's SDK Manager. |
| Android `minSdk` | **26** (Android 8.0) | PRD 3. |
| Android `targetSdk` / `compileSdk` | **36** (Android 16) | Google Play has required API 36 for new apps and updates since 2026-08-31. |
| Application ID | `com.finusam.sahai` | |

The Flutter version is also written in `pubspec.yaml` (`environment: flutter:`) so a mismatched machine fails fast. A version manager (FVM) is optional and not required.

---

## 3. Architecture

Three layers, with dependencies pointing inwards only. See [decision 0001](../decisions/0001-architecture-and-engine.md).

```
┌────────────────────────────────────────────────────────────┐
│ UI (Flutter)                                               │
│  screens, widgets, Riverpod providers, go_router           │
├────────────────────────────────────────────────────────────┤
│ Application (Dart)                                         │
│  actions: complete, undo, set aside, delete, reopen, …     │
│  each action = one transaction: write rows + log event     │
│  notification scheduler, recompute triggers                │
├────────────────────────────────────────────────────────────┤
│ Engine (pure Dart: no Flutter, no database)                │  Data (drift / SQLite)
│  visibility rules (PRD 6), recurrence, presets, day start, │  tables, migrations,
│  due labels, slot ordering, surfaced diff                  │  repositories
└────────────────────────────────────────────────────────────┘
```

- **Engine.** Plain Dart functions over plain data. It takes a snapshot of the tree, the current time and the settings, and returns the Summary cards and the next time anything changes. It never reads the clock or the database itself, so every PRD rule can be tested in milliseconds with any date.
- **Data.** drift on SQLite (section 5). Repositories turn rows into engine data and back.
- **Application.** The only place that writes. Each user action runs in one transaction that updates rows, writes the activity log event, and returns an *undo token*: what's needed to reverse it.
- **UI.** Screens watch Riverpod providers. They don't contain rules.

### Folder layout (created in M1)

```
lib/
  main.dart
  app/            app widget, router, theme
  engine/         pure Dart: tree.dart, visibility.dart, recurrence.dart,
                  presets.dart, day_start.dart, due_label.dart, slots.dart
  data/           drift database, tables, migrations, repositories
  actions/        complete, undo, set_aside, delete, reopen, move, capture, …
  notifications/  schedule planner (pure) + platform adapter
  features/       summary/, set_aside/, explorer/, capture/, settings/, onboarding/
  shared/         clock provider, ids, logging, widgets
test/             unit and widget tests (mirrors lib/)
integration_test/ on-device flows
tool/             scripts (AT coverage report, benchmark data generator)
```

---

## 4. The engine

### 4.1 Tree snapshot

The app keeps an in-memory copy of all non-deleted nodes, loaded once at start and updated after each write. Undo of a delete puts the restored rows back into it. With 10,000 items this is a few MB.

### 4.2 Visibility (PRD 6)

One depth-first walk from each domain, carrying "an ancestor is set aside or deleted" downwards:

1. Skip anything whose ancestor is hidden (check 5).
2. For each project, work out the **current task**: the first task by `sort_order` that is TODO and not deleted, awake or not (PRD 5).
3. A node is a **leaf** if it's TODO, not deleted, and has no TODO non-deleted children. Set-aside children still count as TODO (PRD 5).
4. Apply the type gate (check 6): subtask = lowest-order awake TODO subtask of the current task; task = current task; project = no TODO tasks; stream item = lowest-order awake TODO **non-recurring** item, or any awake recurring item.
5. Resolve the card's **effective group**: the nearest group set on itself or an ancestor (PRD 8.2).

The cost is O(n log n), because sibling lists are sorted. The engine also returns **`nextChangeAt`**: the earliest future wake time, recurring show time or day-start boundary. The app sets a timer for it (AT-034).

### 4.3 Time

- **Clock.** Everything gets the time from an injected `Clock` (`package:clock`). Tests use a fixed or advancing fake clock. Nothing calls `DateTime.now()` directly. There's no standard lint rule for this, so a CI step searches `lib/` for it and fails outside the one clock file.
- **Logical day.** `logicalDate(instant, dayStartHour)` returns the calendar date a moment belongs to. Before the day-start hour (default 4:00 AM), it's still the previous day. This one function drives presets (AT-043, AT-110), due labels (AT-062, AT-063) and recurring show dates (AT-061).
- **Presets.** Computed from the logical day: Tonight = 8 PM, Tomorrow morning = next logical day 8 AM, 3 days later = logical day + 3 at 8 AM, Next week = next Monday 8 AM. Presets in the past are hidden (AT-044). Only the times are user-editable (M7, AT-109): they're stored as JSON in `settings.presets`, with null meaning the PRD times. A Tonight time earlier than the day start, such as 12:30 AM, falls after midnight that night.
- **Where (M3).** `logicalDate` and the presets are in `lib/engine/time.dart`, the set-aside scope in `lib/engine/scope.dart`. They read wall-clock rules in the phone's local zone (`toLocal()`) and return local times; actions store them as UTC.
- **Storage.** Instants (`snooze_until`, `created_at`, `updated_at`, `completed_at`, event times) are stored as UTC milliseconds. A set-aside time is an absolute moment, so it survives a time-zone change (AT-118). Due dates are stored as local calendar dates (`YYYY-MM-DD`) and read in the phone's *current* time zone (AT-081).

### 4.4 Recurring items (PRD 7)

- **Schedule.** Stored as JSON in `recurrence`: frequency (daily, weekly, monthly or yearly), interval, weekdays or day-of-month, and repeat-from (due date or completion date).
- **Next due date.** A pure function. A missing month day falls on the last day (AT-073). Repeating from the due date is based on the *missed* due date, not the payment day (AT-067, AT-068). Repeating from completion is based on the completion's logical date (AT-069): monthly and yearly count from that day, so the chosen day and month don't apply ([E-016](../PRD_Edits.md#e-016-repeating-from-completion-counts-from-the-finish-day)). Whatever the schedule, the next due date is always after the one just finished, stepping on again if needed (#84).
- **Show time.** `due_on − lead_days` at the day-start hour, computed in the current time zone each time rather than stored. A user's own set-aside of an occurrence is stored in `snooze_until` as normal, and the item is awake only when both have passed (AT-072).
- **On the Set-Aside page** ([E-005](../PRD_Edits.md#e-005-recurring-items-waiting-for-their-show-date-are-listed-on-the-set-aside-page)). Waiting recurring items are listed at their effective wake time: the later of the show time and any `snooze_until`. **Wake now** and **Change time** on one store the chosen time in `snooze_until` and set `snooze_overrides_show = true`, so that time replaces the computed show time for this occurrence only. Completing or skipping the occurrence clears both, so the due date and schedule are never touched.
- **Completion.** Write a `completed` event that includes the due date (AT-082), advance `due_on`, keep status TODO (AT-077), and clear `snooze_until`. All of this happens in one transaction, with an undo token that restores the old `due_on` (AT-070, E-001).
- **Skip and Stop repeating.** Skip logs `skipped` and advances `due_on` from the due date. Stop repeating clears the schedule and due date and logs `repeat_stopped`. Each has an undo token, and Undo logs `skip_undone` or `repeat_restored` ([E-011](../PRD_Edits.md#e-011-skip-and-stop-repeating-have-undo-and-the-log-records-them)). An Undo that arrives after the occurrence moved on is refused.
- **Reopen last completion or skip** ([E-018](../PRD_Edits.md#e-018-a-repeating-items-last-completion-or-skip-can-be-reopened), M7). The `completed` or `skipped` event's payload already holds what Undo needs (`due_on`, `next_due_on`, any set-aside), so reopening reuses it. It's offered only for an item's latest completion or skip, only if no `completion_undone`, `skip_undone` or `reopened` event names it, and only while `due_on` still equals its `next_due_on` (so an edit to Next due ends it). Reopening restores the occurrence as it was before the tick, logs `reopened` with `undoes_event_id` and the restored `due_on`, and lets the card surface again (it's a deliberate return, not an Undo), in one transaction. It's in the Explorer menu and the Set-Aside page's sheet, never on the Summary.
- **One wake rule.** `TreeNode.wakeAt` returns when a node comes back, so the Summary, `nextChangeAt`, the Set-Aside list and Wake now agree. Because a show time isn't stored, the catch-up before each write compares the Summary whenever any item has a due date. A bill reaching its show date gets `surfaced` dated at that time (E-002), and no `woke`.
- **Due labels.** "Due Nov 5", "Due today", "N days overdue", measured in logical days (AT-062, AT-063). While one shows, `nextChangeAt` includes the next day start.

### 4.4a One-off due dates ([E-019](../PRD_Edits.md#e-019-one-off-items-can-have-a-due-date-with-a-reminder), M7)

- **Where.** Projects, tasks, subtasks and one-off stream items can have `due_on` without a schedule, plus `due_reminder` (null for On the day, `1_day`, `3_days`, `1_week` or `none`). `TreeNode.hasOneOffDue` tells them apart from repeating items. Domains, streams and repeating items are refused (`cantHaveDueDate`), and a changed date before today is refused (`pastDueDate`); an overdue date can be kept while Remind me changes.
- **No effect on the Summary.** Only repeating items wait for a show date: `wakeAt` ignores a one-off due date, so it never hides an item, brings one onto the Summary or changes the order.
- **Log.** `setDueDate` and `create` log `due_changed` with `old_due_on`, `due_on`, `old_reminder` and `reminder` (by name), never the text, in the same transaction. Completing keeps the due date, so Undo and Reopen bring the label and reminders back.
- **Labels.** The same words as a bill's, with a calendar mark instead of the repeat mark, bold once overdue, and none on a DONE item. In the Explorer: "Task · due Nov 20", with the lock on a locked row.

### 4.5 Surfaced events (PRD 9, PRD_Edits E-001 and E-002)

After each recompute, the engine compares the new card set with the previous one. Each newly visible item gets a `surfaced` event.

- **E-002:** `occurred_at` is the moment the item actually became visible. If it came back while the app was closed, that's the wake or show time that caused it, worked out by the engine, not the time the app was opened.
- **E-001:** for Undo of a completion, the action records `completion_undone` (pointing to the `completed` event) and the restored card gets **no** new `surfaced` event.
- The last known card set is the `summary_visible` table (schema v2, M2): one row per card on the Summary with the time it surfaced. The action that changed the tree recomputes, diffs, writes the `surfaced` events and updates this table **in the same transaction**, so a crash between the two can never log an appearance twice. (Changed 2026-11-04 from "stored in `settings`".)
- **Catch-up (M3).** Every write first records what time alone changed since the last one. Items whose wake time has passed get an automatic `woke` event dated with that time. Cards that appeared because of it get `surfaced` dated with the latest wake time on the card or its ancestors. Then `snooze_until` is cleared on those items, so each wake is logged once. `NodeActions.recompute()` runs only this step; the user's next action can't take the credit for a wake that happened while the app was closed.

### 4.6 Summary order and groups (PRD 8.2, M5)

`summary_slots` stores one position per owner: each project, each stream (its non-recurring card), and each recurring item. The next card for the same owner takes the same slot (AT-088). A card that moves to another group goes to the end (AT-089), and new slots go to the end (AT-090). Dragging changes only slots and group settings, never the tree (AT-092).

How it works (M5 PR 1):

- **Group settings.** `nodes.group_id` is null (follow the parent), `none` for "No group", or a group id ([decision 0006](../decisions/0006-no-group-setting.md), E-013). `Tree.effectiveGroupOf` walks up from the node: it stops at `none`, skips a deleted group (E-014), and returns the first live group it finds. The tree is loaded with the live group ids, and `watchTree` emits again when groups change.
- **Slots follow the Summary.** Every write that recomputes the Summary also checks each card's slot, in the same transaction as the `surfaced` events. A slot already in the card's group keeps its position. A missing slot, or one in another group, moves to the end of the card's group. Slots of owners with no card now are kept, so a recurring item or a set-aside project comes back to its place (AT-091). Positions only need to be in order, so gaps are normal.
- **Layout.** `arrangeSummary` is pure: groups in their order, the default list last, empty groups left out, and cards by slot position. A card without a slot in its group yet goes last in tree order, which is where the next write puts it.
- **Moving a card** within its group renumbers that group's slots, hidden owners' slots included, so they keep their order. The card goes just before the next visible card, or just after the previous one when it's last.
- **Log.** A move within a group logs `reordered`. A move to another group logs `group_changed` and `reordered` (AT-094). Positions in the payload are places in the list the user saw, counted from 0, and groups are effective groups. Undo of a move logs the same events the other way round, each with `undoes_event_id`. Explorer reorders log `reordered` with the group unchanged; the Reorder screen logs only the items that moved, found as those outside the longest run that kept its order (E-015). A group setting on a node whose own card doesn't move logs `group_changed` only. Group create, edit, order and delete log nothing (E-014).

The screens (M5 PR 2):

- **One live read.** The Summary Page is laid out from `watchSummaryLayout`, which reads the tree, the groups and the slots together and emits again when any of them changes, so a move that only touches slots still redraws. Its query has its own SQL text, because drift shares live queries with the same text and plain `SELECT 1` would be `watchTree`'s, which doesn't read slots.
- **Dragging.** Press and hold anywhere on a card lifts it (`LongPressDraggable`). Every card, every group header and, during a drag, a dashed box for each empty group are drop targets; the empty boxes go after the list, so nothing above them moves. Dropping in the same group calls `reorderCard`; dropping in another group calls `moveCardToGroup`, which puts the card at the end there, and shows "Moved to" with Undo. Near the top or bottom edge the list scrolls on its own.
- **No-drag controls (AT-116).** The card sheet watches the layout, so Move up, Move down and "Position 1 of 3 in At laptop" stay current while it stays open. Its Context group line opens the group picker, which sets the group on the card's own item.
- **Group picker.** "Same as" and a separate "No group" appear only when there's a group above to follow or to stay out of; otherwise one "No group" row clears the setting (E-013). New group opens the New group screen and picks the group made there.
- **Icons.** Nine fixed names (`laptop`, `bag`, `home`, `phone`, `car`, `work`, `person`, `document`, `place`) map to Material icons the app already ships. An unknown name shows no icon.

### 4.7 Capture (PRD 8.5, M6)

Captures use the `captures` table that has been in the schema since version 1, so M6 adds no migration; the database stays at version 2.

How it works (M6 PR 1):

- **Actions.** `CaptureActions` adds, edits, deletes and restores captures, each in one transaction. Text is trimmed, but its inner line breaks are kept, so a capture can be a whole list. Editing keeps `created_at`, which is the captured time, so the list keeps its order. Delete is a soft delete, and Undo clears the flag; Remove after making an item is the same action.
- **Events.** Adding writes `captured`: its node is the capture, with node type `capture`, and its payload is `{"source": "app" | "widget" | "share"}`, never the text. Editing and deleting a capture write nothing, as PRD 9 lists no events for them.
- **Making an item.** `NodeActions.create` takes an optional capture id. The item, its `created` event and a `converted` event are written in one transaction. `converted` is about the new item, like `created`, with `{"capture_id": …}` in its payload. A deleted capture is refused. Remove or Keep comes after, as its own step.
- **The list.** `CaptureActions.watch` lists the live captures newest first, with ties in the order they were saved, and counts each one's `converted` events with `json_extract` for "N items made". It reads `captures` and `events`, so it updates after a capture changes or an item is made.
- **Screens.** The Capture tab has a box that grows to about 6 lines, and the list with a Create button and a menu on each capture. The Create form puts the type first. Its "Goes in" picker lists only nodes of that type's parent type, in tree order, with their paths and a search box, and changing the type clears a place that no longer fits. The form shares the Context group line with the node form (`groupSummary`).

The widget and share target (M6 PR 2), per [decision 0007](../decisions/0007-capture-widget-and-share.md):

- **The dialog.** `CaptureActivity` is a see-through `FlutterActivity` that runs `captureMain` (in `lib/main.dart`) instead of `main`. That starts only the theme and `CaptureDialog`, not the router, the reminders or the rest of the app. The activity hands the dialog the shared text and the source (`widget` or `share`) over the `sahai/capture_dialog` method channel. It tells the dialog when its window first has focus, so the dialog can ask for the keyboard again, and shows the "Saved to Sahai Capture" toast as it closes. Tapping outside the dialog does nothing, so a half-typed thought isn't lost; Cancel and Back close it. A failed save keeps the text and says so.
- **Entry points.** `CaptureWidget` is a plain `AppWidgetProvider`: a fixed teal "Capture a thought" bar whose tap opens the activity, with no updates. The activity's `SEND` `text/plain` intent filter puts Sahai in the share sheet. No packages and no permissions.
- **The database.** Both the app and the dialog open it through `openAppDatabase` (`lib/data/app_database.dart`), with `shareAcrossIsolates: true`, so they are two clients of one drift isolate and the file is never written through two connections. The dialog opens it only to save, and closes it straight after. `test/data/shared_database_test.dart` shows a save from a second client reaching the first client's live list straight away, so the Capture tab updates while it's open. Two separate Flutter engines finding the same isolate can only be checked on the phone; the spike saw it work.

### 4.8 Smart capture (M9, [E-020 to E-023](../PRD_Edits.md#e-021-capture-suggests-where-things-go-with-sahais-own-model-on-the-phone))

See [decision 0011](../decisions/0011-smart-capture-own-model.md). Sahai's own placement model, in plain Dart under `lib/engine/suggest/`, with no package and no model file.

- **Splitting** (`splitter.dart`). Lines, bullets and numbers, `;`, "and then", "also", and a comma or "and" before a task verb from `taskVerbs`.
- **The model** (`learner.dart`). `SuggestModel.build(tree, corrections, rules)` gives every domain, stream, open project and open task a TF-IDF word profile: its title twice, the titles under it, and the inputs filed there. Words are stemmed and joined into pairs. Word rarity is counted over domains, projects and streams only. Scores add a vote from the 5 most similar past corrections. The model is rebuilt from the database on every change, which takes milliseconds.
- **Placing** (`placer.dart`). Three stages:
  1. **Domain:** a keyword rule, a domain named in the text, the best score, a starter domain hint (an existing domain with that name or a synonym first), or the most used domain.
  2. **Project or stream:** one named in the text, the project an "about X" or "for X" phrase names, the best score, a new project from the phrase, or the best stream, otherwise a new "To do".
  3. **Parent:** in a project, a task the input clearly belongs to.

  Any new name goes through the user's aliases first. A fuzzy title match flags a likely duplicate. `place(input, model, domain: …)` re-runs stages 2 and 3 when the user picks another domain.
- **Trust** (`trust.dart`). The share of a domain's last 20 placements accepted unchanged. At least 10, and 90% or more, files on its own, but only into existing places and never with a likely duplicate.
- **Actions** (`lib/actions/suggest_actions.dart`).
  - `apply` makes the new levels top-down, the item (with `converted` when its capture is live), the correction, any learned rule and the event, in one transaction. A new level named like a sibling already there is that sibling.
  - The capture is soft-deleted once all its pieces are handled, and `undo` brings it back.
  - It also has `dismiss`, `undo`, `autoFile`, the rule methods and `forgetLearning`.
  - Each watcher uses its own SQL, because drift shares one stream between queries with the same SQL text, whatever tables they read.
- **Screens.** `CaptureSuggestions` under each capture (`lib/features/capture/suggestion_cards.dart`), the `LearnedScreen` in Settings, and onboarding's "What's on your mind?", which saves a capture and opens Capture.
- **Accuracy.** `test/engine/suggest/accuracy_test.dart` keeps floors on a made-up fixture. `tool/suggest_eval.dart` replays the owner's real captures from `private/` (ignored by git) in order and reports the accuracy.

### 4.9 People, speech and Join/Split (M10, [E-024 to E-026, E-028](../PRD_Edits.md#e-024-milestone-m10-people-connections-and-voice-connections-steer-smart-capture))

See [decision 0012](../decisions/0012-connections-and-on-device-speech.md).

- **Connections** (`lib/engine/suggest/connections.dart`, `lib/actions/connection_actions.dart`).
  - A name, what they are to the user, other names, and places linked by id.
  - Naming one adds 0.35 to each of its live places' scores (`SuggestModel.connectionBoost`).
  - A keyword rule for the name of a connection with two or more places is skipped.
  - Filing an item learns names in it (`namesIn`), tied to the correction so Undo removes them.
- **Speech fixes** (`lib/engine/speech/speech_fixes.dart`, `lib/actions/speech_fix_actions.dart`).
  - `applyFixes` makes them as whole words, allowing letters spoken apart.
  - `learnFixes` diffs the dictated text against what was saved and keeps swaps of one to three words that sound alike.
- **Speech to text** (`SpeechChannel.kt`, `lib/app/speech_input.dart`).
  - Uses `SpeechRecognizer.createOnDeviceSpeechRecognizer` only (Android 12+). `available` is false without an on-device recogniser, so no microphone is shown.
  - `RECORD_AUDIO` is asked on the first tap.
  - Names Sahai knows go as `EXTRA_BIASING_STRINGS` (Android 13+).
  - Partial and final text arrive on an event channel. Tests use `FakeSpeechInput`.
- **Join and Split** (`splitter.dart`, `SuggestActions.joinPieces`, `splitPiece`, `undoSplitLesson`).
  - These are rule kinds `join` and `split` in `capture_rules` with an empty `node_id`.
  - A join pairs two lead words, where filler such as "also I need to" is skipped. A split is a lead word that starts a new item at any joint, or exact words with a position.
  - The newest rule wins, by `updated_at`.
- **Screens.**
  - What Sahai has learned has three more sections in `learned_sections.dart`: People and connections, with a page per person; How captures are split; Speech fixes.
  - Cards show "Because of …", put the person's places first in the pickers, and have a More menu with Join and Split.
  - The microphone is in the Capture box.

---

## 5. Data

See [decision 0002](../decisions/0002-database-drift-sqlite.md).

- **Engine:** **drift** on SQLite, opened with `drift_flutter`. Since `sqlite3` 3.x, SQLite is bundled automatically; the old `sqlite3_flutter_libs` package is end-of-life and not used.
- **Threading:** the database runs on a background isolate (a separate Dart thread) so queries never block the UI (PRD 13).
- **File:** `sahai.sqlite` in the app's private storage, in `app_flutter/`, the documents folder `drift_flutter` uses.
- **Journal mode:** WAL (write-ahead log). Recent changes sit in `sahai.sqlite-wal` until a checkpoint copies them into the main file. Android Auto Backup therefore includes **both** `sahai.sqlite` and `sahai.sqlite-wal` (section 8), so a backup is complete even if the app was killed before it could checkpoint. A full checkpoint each time the app goes to the background is kept as a second layer; it keeps the WAL small and usually empty. (Changed 2026-11-04; the plan originally backed up the main file only.)

### Tables (PRD 10)

| Table | Notes |
|---|---|
| `nodes` | All six node types in one table, as in PRD 10. `id` is a UUID v4 string. `status` is null for domains and streams. `due_on` is `TEXT YYYY-MM-DD`; `recurrence` is JSON text. Three additions: `deleted_by_event` ([E-003](../PRD_Edits.md#e-003-deleting-a-node-soft-deletes-everything-under-it-and-undo-restores-exactly-that)), `snooze_overrides_show` (§4.4, E-005) and, from schema v3, `due_reminder` (when a one-off item's due-date reminder arrives; null means On the day, [E-019](../PRD_Edits.md#e-019-one-off-items-can-have-a-due-date-with-a-reminder)). Indexes: `(parent_id, status, is_deleted)` and `(snooze_until)`. |
| `context_groups` | As PRD 10. |
| `summary_slots` | As PRD 10. Primary key `owner_id`. |
| `events` | As PRD 9. Append-only: rows are never updated or deleted, except by retention compaction (M7, see Log retention below). |
| `captures` | As PRD 10. |
| `settings` | A single row, with typed columns per setting plus `updated_at`. Schema v4 adds `auto_file` (M9, E-022). |
| `event_daily_summaries` | Seventh table ([E-004](../PRD_Edits.md#e-004-compacted-activity-log-summaries-live-in-their-own-table)), schema v3 (M7): `id`, `day` (the logical day as `YYYY-MM-DD`), `domain_id`, `group_id`, `event_type`, `count`. Filled by log compaction. Index on `day`. |
| `corrections` | Schema v4 (M9, [E-023](../PRD_Edits.md#e-023-what-sahai-learns-is-stored-on-the-phone-and-can-be-forgotten)): one row per suggestion handled. `input_text`, `suggested_path` and `final_path` (JSON lists of `{type, id?, title}`), `changed_fields`, `outcome`, `created_node_ids` (for Undo), `closed_capture`, `capture_id`. Index on `capture_id`. |
| `capture_rules` | Schema v4 (M9): `kind` (keyword, alias, and from M10 join or split, which have an empty `node_id`, E-028), `pattern` (normalised), `node_id`, `source` (learned or manual), `correction_id` (the fix that taught it, so Undo removes it), `enabled`. |
| `connections`, `connection_places` | Schema v5 (M10, [E-024](../PRD_Edits.md#e-024-milestone-m10-people-connections-and-voice-connections-steer-smart-capture), E-025): a name, `relation`, `other_names` (JSON), `source`, `correction_id`, `enabled`; and one row per linked place by `node_id`. Never in the activity log. |
| `speech_fixes` | Schema v5 (M10, E-026): `heard` (normalised), `meant`, `source`, `enabled`. |
| `summary_visible` | Schema v2 (M2): `node_id`, `surfaced_at`. The cards currently on the Summary, kept in step with the `surfaced` events (§4.5). Not user data: it is rebuilt from the tree, and its only job is to make the surfaced diff survive a restart. |

Every table has `created_at`/`updated_at` in UTC ms and `is_deleted`. Every write sets `updated_at` (AT-010).

### Delete and Undo ([E-003](../PRD_Edits.md#e-003-deleting-a-node-soft-deletes-everything-under-it-and-undo-restores-exactly-that))

Deleting a node flags it and every node under it with `is_deleted = true` and `deleted_by_event = <the delete's event_id>`, in one transaction. Undo clears only the rows carrying that event ID, so anything deleted separately earlier stays deleted (AT-008, AT-009).

### Transactions and undo

Each action (complete, undo, set aside, wake, delete, restore, reopen, move, reorder, convert a capture) is **one transaction**: change rows, write the event, commit. A force-close mid-way leaves either all of it or none of it (AT-119). The action returns an undo token; the snackbar holds it for 5 seconds (AT-025, AT-026), and Undo runs the reverse action, also as one transaction.

### Log retention (PRD 9, M7)

- `compactEventLog` (`lib/data/log_retention.dart`) runs once at each app start, after the first frame, so the Summary never waits for it. The `events_occurred_at` index keeps the search cheap when there's nothing to do.
- Events whose logical day is more than 12 months before today become counts per logical day, domain, group and event type, and the raw rows are deleted, in one transaction. The logical day uses the event's own `tz_offset_minutes` and the current Day starts at, so travel doesn't move an event to another day.
- It keeps the latest `completed` or `skipped` event of each repeating item, because Reopen still needs it ([decision 0009](../decisions/0009-compaction-keeps-reopenable-events.md)).
- It reads only ids, types and times, never task content, and logs nothing.

### Migrations

- drift schema versions. Each released schema is exported as a JSON snapshot into the repo (`drift_dev schema dump`).
- Generated tests migrate **from every released version** to the current one and check that the data survives (PRD 13, AT-012).
- **Before any migration**, the database file is copied to `pre-migration/sahai-v{old}-{timestamp}.sqlite`. The newest two copies are kept, and they're excluded from Auto Backup to protect the 25 MB limit.
- Migrations only add tables and columns, or copy data into new shapes. They never drop data.

---

## 6. State and navigation

See [decision 0003](../decisions/0003-state-management-and-navigation.md).

- **Riverpod** (`flutter_riverpod`) provides the database, clock, engine output and actions to screens. Tests swap in fakes with provider overrides.
- **go_router** handles screens and deep links. A notification tap opens `/summary?focus=<nodeId>` (AT-051). The Explorer's "Open in tree" goes to `/explorer?node=<id>` (AT-029).

### When the Summary recomputes (PRD 6)

- after every action (the action invalidates the snapshot provider)
- on app start, since items may have woken while the app was closed
- on app resume (`AppLifecycleListener`), which also re-reads the time zone
- when `nextChangeAt` arrives (a single `Timer`)

The last three live in `SummaryRefresher` (`lib/app/summary_refresher.dart`, M3). It calls `recompute()`, which logs the wakes, then bumps a tick that `summaryProvider` watches. A settings change (M7) also recomputes, since a new Day starts at or Show before due can make items appear.

### First run and onboarding (PRD 8.1, M7)

- `SahaiApp` opens the database, then builds the router on `/onboarding` only when onboarding was never finished or skipped and there are no areas (`needsOnboarding` in `lib/data/onboarding.dart`). An install with data goes straight to the Summary.
- Each step saves on Next through `NodeActions`, so their `created` events are real. Skip and Go to my Summary set `settings.onboarding_done`.
- The practice step runs the real Summary and Set-Aside screens in their own `ProviderContainer`, on an in-memory copy of what onboarding made ([decision 0008](../decisions/0008-onboarding-practice-copy.md)). `PracticeScope` hides the ways out of the copy: the Settings button and Open in tree.

---

## 7. Notifications (PRD 7, M3 and M4)

See [decision 0005](../decisions/0005-notifications.md).

The approach is to **plan notifications ahead of time with the engine, and reschedule after every change.**

- The planner (pure Dart) steps the engine forward through upcoming wake and show times. Assuming no further user changes, it finds which items will **newly appear on the Summary** at each moment.
  - One item at a moment produces a named notification ("Call Rahul is back", AT-051).
  - Several produce one grouped notification that lists them (AT-050).
  - Different moments produce separate notifications (AT-052).
  - An item that wakes but stays hidden under a set-aside ancestor produces nothing (AT-054).
  - Items with Remind me off, or all items when notifications are off in Settings, produce nothing (AT-053, AT-056).
- **Recurring items** get two reminders at the reminder time (default 9:00 AM): one on the show day and one on the due day if still not done (AT-078). The due-day reminder ignores set-aside ancestors (AT-079). Owner decisions from M4 (plan 0006):
  - The due-day reminder also fires when the bill itself is set aside.
  - The show-day reminder fires when the bill itself is set aside, but not while an ancestor hides it (PRD 7). A bill set aside past its show day also gets "is back" when it wakes, if Remind me is on.
  - With no lead days the two reminders fall on one day, so only the due-day one is sent.
  - A group whose dates differ reads "2 items are due", and each line gives its own date.
  - Tapping a reminder for a bill that isn't on the Summary opens its sheet, with a note saying why.
- **One-off due dates (E-019, M7)** get a reminder on the day of their Remind me choice and one on the due day while not done, at the same reminder moment as a bill's (`dueReminderAt`, shared with the form). Both get through set-aside ancestors and earlier steps; the item stays off the Summary. The early one reads "is due Fri, Nov 20". Tapping one for a hidden item opens its sheet saying why (set aside, or waiting for an earlier step), with Mark done (not when locked, E-007), Change due date (the edit form) and Open in tree.
- **Rescheduling.** Everything is cancelled and rescheduled after each action, on app start, on resume and after a time-zone change. The phone's own alarm list survives restarts through the plugin's boot receiver (AT-057).
- **Late reminders (#77).** Rescheduling would cancel a reminder whose time has passed but that Android hasn't delivered. So the app first reads the plugin's pending list, which holds only undelivered reminders, and each reminder carries its time because that list gives none. A due-date reminder (a bill's or a one-off item's) that's late, still applies and is for an item not on the Summary shows at once, with an id from 1000 up so a scheduled reminder can't replace it. Anything else late is dropped: with the app open, a card on the Summary needs no reminder.
- **Horizon.** The plan covers the next **60 days**, capped at **100 scheduled notifications**. Android allows 500 alarms per app. If the app isn't opened for over 60 days, later reminders aren't scheduled. This is listed as risk R4.
- **Inexact by default.** Reminders may arrive late, usually within an hour (PRD 7, E-012). That's Android's limit on Android 12 and higher, and Doze or battery saver can make it later. With "Exact reminders" on, the app asks for Android's alarm permission (`SCHEDULE_EXACT_ALARM`; Android 14 and higher deny it by default and send the user to a system screen) and uses exact scheduling (AT-058).
- **Notification permission.** On Android 13 and higher, `POST_NOTIFICATIONS` is requested the first time the user sets something aside, never at launch (AT-055).
- **Fixed moments, scheduled in UTC (M3).** A set-aside wake time is a fixed moment, so reminders are scheduled in UTC and need no time-zone database or zone name. Rescheduling on resume covers a time-zone change. Recurring reminders at a local clock time (M4) work the same way: the planner works out the moment of 9:00 AM local when it plans. If the phone changes zone, a reminder already scheduled stays at the old local time until the app is next opened. The owner accepted that limit for v1 on 2026-11-06 (#74).
- **Where it runs.** `ReminderSync` (app layer) replans whenever the tree or the settings change and on resume, then hands the worded messages to `Reminders`, an interface with a plugin version for the phone and a fake for tests.

**Packages:** `flutter_local_notifications` (schedule, group, boot restore, exact alarms) and `timezone` (the scheduling type the plugin requires). `flutter_timezone` was dropped on 2026-11-05 because UTC scheduling doesn't need the zone name. The plugin needs Java 8+ library desugaring (`desugar_jdk_libs` 2.1.4, a build-time Android library, approved 2026-11-05).

---

## 8. Android configuration

### Permissions (final list for v1)

| Permission | Why | When |
|---|---|---|
| `POST_NOTIFICATIONS` | Wake and bill reminders (Android 13+) | Asked at the first set aside |
| `RECEIVE_BOOT_COMPLETED` | Restore scheduled reminders after a restart, through the plugin's boot receiver (AT-057) | Declared in our manifest (M3) |
| `SCHEDULE_EXACT_ALARM` | Only used if "Exact reminders" is on | Declared in our manifest; Android's alarm screen opens when the setting is turned on |
| `VIBRATE` | Notification vibration | Added by the plugin |
| `RECORD_AUDIO` | Speaking a capture with the on-device recogniser (M10, E-026, approved 2026-12-08) | Asked the first time the microphone is tapped |

The manifest also declares the plugin's two receivers, both not exported: one fires scheduled reminders, the other restores them after a restart or an app update.

**No `INTERNET`, no `ACCESS_NETWORK_STATE`.**
- Flutter adds `INTERNET` to the **debug and profile** manifests so hot reload works. That's expected, and those builds are never shipped.
- The **release** manifest gets a `tools:node="remove"` rule for both network permissions, so a plugin can't sneak one in.
- CI inspects the built release APK and fails if any network permission appears (AT-011).

Each permission still needs the owner's approval when it's added, as with packages.

### Auto Backup (PRD 3, M7)

- `android:allowBackup="true"`, with `fullBackupContent="@xml/backup_rules"` (Android 11 and lower) and `dataExtractionRules="@xml/data_extraction_rules"` (Android 12 and higher, with the same rules for `<cloud-backup>` and `<device-transfer>`). No permission is needed.
- The rules **include** `app_flutter/sahai.sqlite` and `app_flutter/sahai.sqlite-wal` in the `root` domain (the app's private storage) and the shared preferences. Once any rule includes something, Android backs up only what's included, so `sahai.sqlite-shm` (a cache SQLite rebuilds), `pre-migration/` and the rest of `app_flutter/` stay out. Caches and `no_backup/` are never backed up. A unit test reads both rule files so a rule can't go missing.
- Checked against Android's documentation on 2026-11-20: Android shuts the app down before backing it up, so the database and its WAL are copied as a consistent pair. Apps targeting Android 12 or higher need `dataExtractionRules` for phone-to-phone transfer, and `fullBackupContent` still covers Android 11 and lower.
- The WAL is checkpointed each time the app goes to the background (`DataUpkeep`), as a second layer.
- The restore test (AT-111) is run with uncheckpointed changes in the WAL, to prove the backup carries the latest edits.
- The database size (the main file and its WAL, the files that are backed up) is shown in Settings against 20 MB, with a warning above it (AT-112).
- Restore is tested on a real device with `adb shell bmgr` (AT-111).

### Signing and release (M8)

- The upload keystore and `key.properties` stay off the repo (already in `.gitignore`). Play App Signing holds the app signing key.
- Builds are Android App Bundles (`.aab`). `versionName` follows the milestone tag; `versionCode` increases with every upload.

---

## 9. Testing

| Level | Tool | What it covers | Where it runs |
|---|---|---|---|
| **Unit** | `flutter test` | Engine rules, recurrence, presets, labels, notification planner, actions and repositories against an in-memory SQLite database, migrations | Every PR (CI) |
| **Widget** | `flutter test` | Each screen with fake providers: cards, snackbar Undo, pickers, menus, accessibility labels, large fonts. Every screen is checked at normal size and 200% text for labelled buttons, 48 dp tap targets and overflow (`a11y_screens_test.dart`, `m7_accessibility_test.dart`) | Every PR (CI) |
| **Integration** | `integration_test` | Key flows on an emulator or phone: restart persistence, reorder, complete and undo | Before merging a milestone into `main`, and on demand |
| **Real device (manual)** | Phone | Notifications with the app closed, restarts, widget, share sheet, backup restore, TalkBack, release checks | Listed in each PR; recorded in the AT sheet |

- **Naming:** a test that covers an acceptance test starts with its ID, e.g. `test('AT-034 waking subtask takes its place back', …)`. Tests for PRD edits use the edit ID, e.g. `E-002 …`.
- **Fake clock:** time tests set the clock to the AT sheet's dates (November 2026; Nov 1 is a Sunday) and advance it. Times are stored as UTC moments, so time-zone tests compare the same moment written as UTC and as local time; a real zone switch, such as Asia/Kolkata to Asia/Dubai, is a check on the phone (AT-081, AT-118).
- **Coverage report:** a small script in `tool/` lists the AT IDs found in test names and compares them with the matrix, so gaps show up in PRs.
- **Performance:** a generator (`test/perf/at114_speed.dart`, M7) fills a throwaway database with a little over 10,000 items and times opening it to the first Summary frame and a recompute after completing an item. It adds to the M2 engine benchmark (`tool/benchmark.dart`), which times the engine alone on 10,000 items, by timing the database and the first Summary frame as well. Run on a computer it reports times without checking them, since debug builds are much slower. The real check (AT-114) is a profile build on a mid-range phone: `flutter drive --profile --driver=test_driver/integration_test.dart --target=integration_test/speed_test.dart` (`flutter test` has no profile mode). `flutter drive` stops and uninstalls the app when it finishes, which deletes its data, so it runs only on a spare phone or an emulator, never the owner's phone. Android's own start-up is timed with `adb shell am start -W` on the release build, with the screen on and unlocked.
- **Atomic writes:** AT-119 makes SQLite refuse the log write with a temporary trigger and checks that the change itself was rolled back.
- **Bug fixes:** a failing test comes first (CLAUDE.md).

The full mapping of all 124 tests is in [test-matrix.md](test-matrix.md).

---

## 10. Continuous integration (design only; built in M1)

GitHub Actions, on every PR into `dev` or `main`:

1. Set up Flutter 3.47.3 (from the pinned version).
2. `flutter pub get`
3. `dart format --output=none --set-exit-if-changed .`
4. `flutter analyze` (fails on any warning)
5. `flutter test` (unit and widget)
6. `flutter build apk --release` (debug-signed; no real keys in CI)
7. A permission check on the release APK, which fails on `INTERNET` or `ACCESS_NETWORK_STATE`.
8. A search of `lib/` that fails if `DateTime.now()` is used outside the clock file.

Notes:
- A private repo on GitHub Free gets 2,000 Actions minutes a month. A run should take about 6–10 minutes.
- Integration tests on an emulator are a separate, manually started workflow, so they don't use up the minutes.
- Signed release builds stay manual until M8. Keys never go into CI before then.

---

## 11. Privacy in the code

- **Logging.** One small `log` helper that accepts IDs, types and counts only. There's no way to pass task or capture text, and `avoid_print` is on. Release builds log nothing to the console.
- **No network code.** No HTTP client package is a dependency, and the CI permission check backs this up.
- **Smart capture** (M9) runs entirely on the phone. Its log events carry ids and changed field names only, and its corrections live in the database like captures (E-023).
- **People and speech** (M10). Connection names and speech fixes stay in the database and never reach the activity log (E-025). Audio is handled by Android's on-device recogniser; Sahai never receives or keeps it (E-026).
- **Send feedback** (M7) opens the user's email app with an Android `ACTION_SENDTO` intent, using a few lines of our own Kotlin in `MainActivity` through the `sahai/app` platform channel (a bridge from Dart to Android code). Only the address and the subject "Sahai feedback (version)" are filled in; the body is empty. The same channel gives the version for About, so no package is needed. Sahai itself sends nothing, and no manifest change was needed.

---

## 12. Dependencies

Current versions were checked on pub.dev on 2026-10-30. Each package is added only in the milestone shown, after approval (see the note at the top), with its exact version pinned. Versions are re-checked when added, and the newest stable release is pinned in `pubspec.yaml` (no `^` ranges). `pubspec.lock` is committed.

| Package | Version | License | Publisher | Last release | Purpose | From |
|---|---|---|---|---|---|---|
| `drift` | 2.35.3 | MIT | simonbinder.eu | 2026-10-23 | Typed SQLite, migrations | M1 |
| `drift_flutter` | 0.3.1 | MIT | simonbinder.eu | 2026-07-11 | Opens the database on a background isolate | M1 |
| `drift_dev` (dev) | 2.35.2 | MIT | simonbinder.eu | 2026-10-23 | Code generation, schema dumps, migration tests | M1 |
| `build_runner` (dev) | 2.17.1 | BSD-3 | tools.dart.dev | 2026-10-14 | Runs code generation | M1 |
| `flutter_riverpod` | 3.4.3 | MIT | dash-overflow.net | 2026-09-03 | State management | M1 |
| `go_router` | 18.1.2 | BSD-3 | flutter.dev | 2026-10-29 | Navigation, deep links | M1 |
| `clock` | 1.1.3 | Apache-2.0 | tools.dart.dev | 2026-08-28 | Injectable clock for tests | M1 |
| `uuid` | 4.6.0 | MIT | yuli.dev | 2026-07-15 | UUID primary keys | M1 |
| `intl` | 0.20.3 | BSD-3 | dart.dev | 2026-06-25 | Date and time formatting | M1 |
| `flutter_lints` (dev) | 6.0.0 | BSD-3 | flutter.dev | 2025-05-27 | Official lint rules | M1 |
| `flutter_local_notifications` | 22.3.3 | BSD-3 | dexterx.dev | 2026-10-25 | Scheduled, grouped notifications | M3 |
| `timezone` | 0.11.2 | BSD-2 | labs.dart.dev | 2026-10-12 | Time-zone-aware schedules | M3 |
| `desugar_jdk_libs` (Android build) | 2.1.4 | GPL-2.0 with Classpath Exception | Google (com.android.tools) | 2024 | Java 8+ APIs the notifications plugin needs on older Android | M3 |

All of these are actively maintained (released within the last 6 months, except `flutter_lints`, the official and stable Flutter lint set) and score 110–160 out of 160 pub points. `sqlite3`, `path_provider` and `path` come in automatically through drift; the lock file pins them.

**Considered and not chosen:** `flutter_timezone` (planned for M3, dropped 2026-11-05 because reminders are scheduled in UTC), `sqflite` (hand-written SQL, no generated migration tests), `sqlite3_flutter_libs` (end-of-life), `flutter_bloc` (more boilerplate for a two-person team), `very_good_analysis` (stricter than needed; can be revisited), `url_launcher` (a few lines of Kotlin are enough for one email draft), `home_widget` and `receive_sharing_intent` (the M6 spike showed a plain Android widget and an intent filter are enough; [decision 0007](../decisions/0007-capture-widget-and-share.md), 2026-11-16).

---

## 13. Milestone breakdown

Before each milestone: wireframes approved (PRD 16), the developer's estimate, and a saved checklist in `docs/plans/`.

| # | Builds | Engine and data work | Key risks / spikes | ATs (Must) |
|---|---|---|---|---|
| **M1** Foundations | Flutter project, CI, lint rules, database and migration setup, Explorer (create, edit, reorder, move, delete with Undo, lock markers) | Tables, UUIDs, `updated_at`, soft delete, clock provider, actions and undo tokens, pre-migration copy | Confirm `sqlite3` 3.x builds on the dev machine and adds no permissions; set up the release-manifest network guard | 12 (11) |
| **M2** Core loop | Visibility engine, Summary, complete with Undo, reopen, card path, activity log | Engine (4.2), surfaced diff (E-001, E-002), events | **10,000-item benchmark now**, not in M7 | 20 (17) |
| **M3** Set aside | Set-aside picker (presets, scope), Explorer set-aside, Set-Aside page, notifications | Logical day, presets, `nextChangeAt` timer, notification planner | Notification behaviour with the app closed differs by phone maker: test on 2+ devices | 28 (22) |
| **M4** Recurring | Schedules, due labels, skip, stop repeating, recurring reminders | Recurrence functions, show-time calculation | Time-zone and month-end edge cases; a full simulated month with the fake clock | 22 (17) |
| **M5** Groups and order | Groups, inheritance, drag between groups, saved positions | Slots (4.6) | Drag-and-drop accessibility needs button alternatives (AT-116) | 12 (9) |
| **M6** Capture | Scratchpad, convert form, widget, share target | Captures, `captured`/`converted` events | The widget is a button that opens a lightweight text dialog, since Android widgets can't hold a text field ([E-009](../PRD_Edits.md#e-009-the-v1-home-screen-widget-opens-a-lightweight-text-capture-dialog)): spike, then a decision record. Done: [decision 0007](../decisions/0007-capture-widget-and-share.md), no packages | 10 (9) |
| **M7** Polish and safety | Onboarding, full Settings, backup rules, 20 MB warning, log retention, accessibility, speed check, the year on due dates (#85), Reopen for repeating items (#86), due dates on one-off items (#87) | Retention compaction; reopening a repeating item (E-018); reminders for one-off due dates (E-019) | Backup restore on a real device; TalkBack pass; due reminders through a set-aside area | 25 (10) |
| **M8** Release prep | Icon, store listing, privacy policy, Data safety form, testing track upload | — | Play Console account type and the 12-tester rule (PRD 2) | 4 (3) |
| **M9** Smart capture ([E-020](../PRD_Edits.md#e-020-milestone-m9-smart-capture-comes-before-the-play-release)) | Suggestion cards, chips and picker, filing on its own with Undo, What Sahai has learned, "What's on your mind?" in onboarding | Own on-phone placement model (4.8), schema v4 (`corrections`, `capture_rules`, `auto_file`) | Accuracy on real captures, measured with `tool/suggest_eval.dart`; words outside the starter lists need one fix first | 11 (9) |
| **M10** People, connections and voice ([E-024](../PRD_Edits.md#e-024-milestone-m10-people-connections-and-voice-connections-steer-smart-capture)) | People and connections, speech fixes and split rules in What Sahai has learned; "Because of"; Join and Split on cards; the microphone | Connections and speech fixes (4.9), schema v5, the on-device speech channel | Phones without an on-device recogniser get no microphone; speech quality is the phone's | 8 (8) |

---

## 14. Risks

| # | Risk | Mitigation |
|---|---|---|
| R1 | A plugin adds `INTERNET` through manifest merging | `tools:node="remove"` in the release manifest, plus the CI APK check |
| R2 | Summary too slow at 10,000 items | Pure in-memory engine; benchmark from M2; cache the snapshot and update it after each write |
| R3 | Phone makers delay or kill scheduled notifications | Plan ahead with the OS alarm list (no background job needed); test on 2+ brands; "Exact reminders" option |
| R4 | Reminders stop if the app isn't opened for 60+ days | Horizon of 60 days, rescheduled on every open. If this matters, a periodic background job could extend it later (an extra package, so it needs approval) |
| R5 | Auto Backup copies a database mid-write, or goes over 25 MB; or the app is killed before checkpointing, so the main file alone is stale | The main file and the WAL are both backed up (the WAL is at most about 4 MB before SQLite checkpoints on its own); WAL checkpoint on background; size warning; log retention |
| R6 | Day-start and time-zone bugs | One `logicalDate` function, table-driven tests with the AT sheet's dates, time-zone switch tests |
| R7 | Migrations lose data | Generated migration tests from every released schema, plus the pre-migration copy |
| R8 | Wireframes aren't ready when a milestone starts | PRD 16 makes them a gate. `docs/design/` is still empty, so M1's Explorer wireframes are needed first |

---

## 15. Open questions for the owner

None at the moment. New questions are raised with the owner (or as `prd-question` issues), never guessed, and each answer is added to `PRD_Edits.md`.

### Already answered

| Question | Edit | Answer |
|---|---|---|
| What does Undo of a completion log? | [E-001](../PRD_Edits.md#e-001-undo-of-a-completion-is-logged-as-completion_undone) | `completion_undone`; the restored card gets no new `surfaced` event |
| What time does a `surfaced` event use if the app was closed? | [E-002](../PRD_Edits.md#e-002-a-surfaced-event-uses-the-wake-time) | The moment the item became visible |
| Q1: Does deleting a node also flag the rows under it? | [E-003](../PRD_Edits.md#e-003-deleting-a-node-soft-deletes-everything-under-it-and-undo-restores-exactly-that) | Yes, everything under it. Undo restores exactly what that delete removed (`deleted_by_event`) |
| Q2: Where do compacted log summaries live? | [E-004](../PRD_Edits.md#e-004-compacted-activity-log-summaries-live-in-their-own-table) | A seventh table, `event_daily_summaries` |
| Q3: Are bills waiting for their show date on the Set-Aside page? | [E-005](../PRD_Edits.md#e-005-recurring-items-waiting-for-their-show-date-are-listed-on-the-set-aside-page) | Yes, listed at their show time, with Wake now and Change time for this occurrence only |
| Q4: Is v1 English-only? | [E-006](../PRD_Edits.md#e-006-v1-is-english-only) | Yes, with all text kept in one place for later translation |

### Assumptions (tell me if any are wrong)

- **Moving an item** keeps its type. It can only go under a valid parent type, e.g. a subtask moves to another task, a task to another project, a stream item to another stream, a project or stream to another domain (AT-006).
- **Reordering a task above the current task** makes it the new current task, because the PRD defines the current task by order.
- **Settings live in the database**, not in Android's shared preferences, so one backup file holds everything.
