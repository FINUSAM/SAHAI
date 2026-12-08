# PRD edits

Changes and clarifications to [`PRD.md`](PRD.md) that the owner has approved but that aren't in the PRD text yet.

**Read the PRD and this file together.** Where they differ, this file wins, because it's newer.

## Rules

- Each entry needs the owner's explicit approval. Claude adds an entry only for a change the owner has approved, for example the owner's answer to a PRD question.
- Entries are numbered `E-001`, `E-002`, … and are never deleted, so the history stays visible.
- When the owner updates `PRD.md` to include an entry, its status changes to **Merged into PRD.md (date)**.
- If an entry changes what an acceptance test expects, or needs a new test, list it under **Affects**.

**Status values:** Approved, not yet in PRD.md · Merged into PRD.md (date) · Withdrawn (date, reason)

---

## E-001: Undo of a completion is logged as `completion_undone`

- **PRD section:** 9 (Activity Log), with 7 (Complete, Recurring items)
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-10-30
- **Status:** Approved, not yet in PRD.md

**Change**

- Add `completion_undone` to the event types in section 9.
- When the user taps Undo after completing an item, the original `completed` event stays in the log, and a `completion_undone` event is added after it.
- Its payload holds the `event_id` of the `completed` event it cancels. For a recurring item it also holds the due date that was restored.
- Undo restores the previous card as if the tap never happened, so the restored card doesn't get a new `surfaced` event and keeps its original surfaced time. A card that briefly replaced it keeps its own `surfaced` event, because it really did appear.

**Reason**

- The activity log stays append-only (rows are only added, never changed or removed). That keeps it trustworthy and helps Phase 3 sync.
- `reopened` means a deliberate reopen from the Explorer. Keeping undone taps separate stops them from misleading the Phase 2 planner, for example when measuring the time from surfaced to done.
- It mirrors Undo of a delete, which already has its own event (`restored`).

**Affects:** AT-025, AT-070 (an automated test checks the `completion_undone` event in each). AT-032 is unchanged.

---

## E-002: A `surfaced` event uses the wake time

- **PRD section:** 9 (Activity Log), with 6 (recompute triggers)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-10-30
- **Status:** Approved, not yet in PRD.md

**Change**

- An item's `surfaced` event records the moment it actually became visible on the Summary, not the moment the app noticed.
- If the item came back while the app was closed, `occurred_at` is the time that made it visible again: its own wake time, an ancestor's wake time, or a recurring item's show date (the start of that day, per "Day starts at"). The event is written when the app next recomputes, but carries that earlier time.
- `tz_offset_minutes` is the local offset at that moment.

**Reason**

- Time-of-day patterns and the time from surfaced to done would be wrong if they used the time the app happened to be opened.

**Affects:** AT-031 (unchanged), plus a new automated test: an item that wakes while the app is closed gets a `surfaced` event at its wake time.

---

## E-003: Deleting a node soft-deletes everything under it, and Undo restores exactly that

- **PRD section:** 5 (Deleted), 7 (Delete), 10 (Data Model)
- **Type:** Clarification, with a data model addition
- **Decided by:** FINUSAM, 2026-10-30
- **Status:** Approved, not yet in PRD.md

**Change**

- Deleting any node sets `is_deleted = true` on that node **and on every node under it**: a domain's streams, stream items, projects, tasks and subtasks; a project's tasks and subtasks; and so on.
- `nodes` gains one column, `deleted_by_event`, holding the `event_id` of the `deleted` event that flagged the row.
- Undo (and the `restored` event) clears `is_deleted` only on rows flagged by that same delete. Anything the user had deleted separately before stays deleted.

**Reason**

- Matches AT-009 ("their rows still exist with is_deleted = true") and makes each row's state clear on its own, which helps Phase 3 sync.
- Recording which delete flagged each row keeps Undo exact (AT-008).

**Affects:** AT-008, AT-009, plus a new automated test: Undo of a project delete doesn't bring back a task that was deleted earlier on its own.

---

## E-004: Compacted activity log summaries live in their own table

- **PRD section:** 9 (Retention), 10 (Data Model)
- **Type:** Addition (seventh table)
- **Decided by:** FINUSAM, 2026-10-30 (delegated to the technical plan)
- **Status:** Approved, not yet in PRD.md

**Change**

- Add a table `event_daily_summaries`: `id`, `day` (local calendar date), `domain_id`, `group_id`, `event_type`, `count`, `created_at`, `updated_at`.
- When raw events pass 12 months, compaction adds their counts to this table and removes the raw rows, in one transaction.

**Reason**

- Keeps `events` strictly one row per real action, so its meaning never changes.
- Summaries have a different shape from events and are easier to query in their own table.

**Affects:** AT-113.

---

## E-005: Recurring items waiting for their show date are listed on the Set-Aside page

- **PRD section:** 7 (Recurring items), 8.3 (Set-Aside Page)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-10-30
- **Status:** Approved, not yet in PRD.md

**Change**

- A recurring item waiting for its next show date counts as set aside for the Set-Aside page. It's listed with the other items, soonest first, with title, path, wake time (its show time) and time remaining.
- **Wake now** brings it onto the Summary immediately with its real due label (e.g. "Due Dec 5"). The due date and schedule don't change.
- **Change time** moves only this occurrence's show time, earlier or later. The due date and the schedule after it don't change.
- If the user has also set the occurrence aside, it's listed once, at whichever time is later, because that's when it actually returns.
- If its stream or domain is set aside, it's listed under that ancestor rather than on its own (as in PRD 8.3 and AT-047).

**Reason**

- The Set-Aside page shows everything that's away and when it comes back, including bills between cycles.

**Affects:** AT-046, AT-047, plus a new automated test: a paid bill is listed on the Set-Aside page until its show date, and Wake now shows it with its real due label.

---

## E-006: v1 is English-only

- **PRD section:** 8 (Screens), 13 (Non-functional)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-10-30
- **Status:** Approved, not yet in PRD.md

**Change**

- v1's interface is in English only.
- All user-facing text is kept in one place in the code, so translations can be added later without rewriting screens.
- Dates and times are formatted for the phone's locale settings (e.g. 12- or 24-hour clock).

**Affects:** none.

---

## E-007: Locked tasks can't be marked done in the Explorer

- **PRD section:** 4 (Task), 8.4 (Explorer)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-10-30 (approved with the M1 wireframes)
- **Status:** Approved, not yet in PRD.md

**Change**

- In the Explorer, a locked task (a task after the current task) shows a lock icon instead of a checkmark, and has no "Mark done" action.
- It can be marked done once it unlocks, that is, once it becomes the current task.
- Its subtasks can still be added, edited, reordered and moved while it's locked.

**Reason**

- Tasks are sequential (PRD 4). Completing a later task before the current one would break the one-step-at-a-time order.

**Affects:** AT-007 (unchanged), plus a new automated test: a locked task offers no checkmark or Mark done action until the task before it is done.

---

## E-008: Adding or moving work into a DONE item reopens it

- **PRD section:** 7 (Reopen), 8.4 (Explorer)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-10-30 (answer to a question raised while building the M1 Explorer)
- **Status:** Approved, not yet in PRD.md

**Change**

- Adding a TODO item under a DONE item reopens that item and every DONE ancestor above it, as Reopen does. For example, adding a subtask to a DONE task reopens the task, and its project too if that was DONE.
- Moving a TODO item under a DONE item does the same. Moving a DONE item changes no statuses.
- As with Reopen, reopening an earlier task makes it the current task again, and later tasks re-lock but keep their own progress.
- The change is one transaction: the `created` event (for an add) and a `reopened` event on the nearest reopened item, whose payload lists the other reopened ancestors and what caused it.

**Reason**

- PRD 7 says a DONE parent never holds a TODO child. Reopening keeps that true without making the user reopen things by hand first.

**Affects:** new automated tests, `E-008 …`. No acceptance test changes.

---

## E-009: The v1 home-screen widget opens a lightweight text-capture dialog

- **PRD section:** 8.5 (Capture, entry points outside the app)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-11-04
- **Status:** Approved, not yet in PRD.md

**Change**

- The v1 home-screen widget is a button. Tapping it opens a small capture screen over whatever the user is doing: a text box and Save, nothing else. Saving closes it without opening the full app.
- Text shared from another app (the share target) still lands in Capture as PRD 8.5 describes.

**Reason**

- Android app widgets can't contain an editable text field, so typing can't happen inside the widget itself. A tap-to-type dialog is the closest Android allows and still meets "quick entry" and "capture works from anywhere" (PRD 16, M6).

**Affects:** AT-099 (the widget check includes the dialog).

---

## E-010: In Phase 2 the widget records voice, and captures carry AI proposals

- **PRD section:** 8.5 (Capture, v2), 11 (Phase 2 features)
- **Type:** Addition (Phase 2 only)
- **Decided by:** FINUSAM, 2026-11-04
- **Status:** Approved, not yet in PRD.md

**Change**

- In Phase 2 the home-screen widget is a single record button: one tap starts recording, the next tap stops it. The user can record several clips without opening the app.
- In the app, the Capture section lists each clip with its transcription and the AI's proposed items (PRD 11, "AI parsing"). Each proposal offers **Accept**, **Fix** (the AI revises it from the user's correction), **Edit** (the user changes it by hand) and **Discard**.
- This stays in Phase 2. v1 capture remains the plain-text scratchpad of PRD 8.5, with the widget of E-009.

**Reason**

- Records the intended Phase 2 widget and review flow now, so the v1 Capture section and the `captures` table are designed to grow into it without rework.

**Affects:** none in v1. Phase 2 acceptance tests are written when Phase 2 is planned.

---

## E-011: Skip and Stop repeating have Undo, and the log records them

- **PRD section:** 7 (Recurring items), 9 (Activity Log)
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-11-06 (approved with the M4 wireframes and plan 0006, open question 1)
- **Status:** Approved, not yet in PRD.md

**Change**

- Skip this occurrence and Stop repeating both offer Undo for 5 seconds, as Complete does.
- Add three event types to section 9: `skip_undone`, `repeat_stopped` and `repeat_restored`.
- `repeat_stopped` is logged when the user stops repeating an item. Its payload holds the schedule, due date and lead days that were cleared.
- Undo of a skip adds `skip_undone`, and Undo of Stop repeating adds `repeat_restored`. The original event stays in the log, and the new event's payload holds the `event_id` of the event it cancels. `skip_undone` also holds the due date that was restored.
- Undo restores the previous card as if the tap never happened, so a restored card doesn't get a new `surfaced` event (as in E-001).

**Reason**

- PRD 7 says every action can be reversed, but only completions and deletions have Undo, and PRD 9 has no event for these actions.
- The activity log stays append-only, so an undone action needs its own event, as `completion_undone` (E-001) and `restored` already do.

**Affects:** new automated tests, `E-011 …`. AT-071 and AT-080 are unchanged.

---

## E-012: Reminders may arrive late, usually within an hour

- **PRD section:** 7 (Notifications)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-11-07 (answer to PRD question #81)
- **Status:** Approved, not yet in PRD.md

**Change**

- In section 7, "Reminders use inexact scheduling by default and may arrive a few minutes late" becomes "Reminders use inexact scheduling by default and may arrive late, usually within an hour". The sentence on Exact reminders stays as it is.

**Reason**

- On Android 12 and higher, Android delivers an inexact alarm within an hour of its time, and possibly later under Doze or battery saver. The app can't promise a few minutes.

**Affects:** none. No acceptance test relies on the old wording.

---

## E-013: "No group" can override an inherited group

- **PRD section:** 8.2
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-11-07 (approved with the M5 wireframes)
- **Status:** Approved, not yet in PRD.md

**Change**

- A node can have one of three group settings: follow its parent (the default), a named group, or "No group".
- "No group" stops inheritance. The card goes in the default list, even if an ancestor has a group. Nodes below it follow it, unless they have their own setting.
- Dragging a card to the default list sets "No group" on that item only, as dragging to a group does. If no ancestor has a group, it clears the setting instead.
- The group picker offers "Same as <parent>" and "No group" only when an ancestor has a group. Otherwise it has a single "No group" row that clears the setting.

**Reason**

- PRD 8.2 lets an item choose a different group from its parent, but not choose none. A card dragged out of an inherited group would jump straight back.

**Affects:** new automated tests, `E-013 …`. AT-085 to AT-087 are unchanged.

---

## E-014: Deleting a context group

- **PRD section:** 8.2, 8.6
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-11-07 (approved with the M5 wireframes)
- **Status:** Approved, not yet in PRD.md

**Change**

- Deleting a group has no "Are you sure?" step. It offers Undo for 5 seconds, as Delete does elsewhere.
- Items keep their setting underneath, and a deleted group counts as unset. Each one follows the next group up the tree, or goes to the default list.
- Cards that change group this way go to the end of their new group.
- Undo restores the group and its items' settings exactly.
- Deleting a group writes no events to the activity log, because a group isn't a node.

**Reason**

- PRD 8.2 and 8.6 let the user manage groups, but don't say what happens to their items when one is deleted.

**Affects:** new automated tests, `E-014 …`.

---

## E-015: Every order change is logged

- **PRD section:** 9
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-11-07 (approved with the M5 wireframes; settles #44)
- **Status:** Approved, not yet in PRD.md

**Change**

- `reordered` covers the Explorer as well as the Summary. Reorders and Move up or Move down in the Explorer each log it, with the old and new position and the group unchanged.

**Reason**

- PRD 9 lists `reordered` without saying where it applies, and M1's Explorer reorder doesn't log it. Logging every order change gives the Phase 2 planner the full picture.

**Affects:** new automated tests, `E-015 …`. AT-094 is unchanged.

---

## E-016: Repeating from completion counts from the finish day

- **PRD section:** 7 (Recurring items)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-11-08 (answer to #84)
- **Status:** Approved, not yet in PRD.md

**Change**

- For monthly and yearly items that repeat from the completion date, the next due date counts from the day the item is finished. Monthly, finished on Nov 5, gives Dec 5. Yearly, finished on Nov 5, 2026, gives Nov 5, 2027. A day the month doesn't have falls on its last day, so monthly finished on Jan 31 gives Feb 28.
- The schedule form doesn't ask for a day of the month, or a month, for these schedules, because they don't apply.
- For every schedule, the next due date is always later than the one just finished. If the count lands on or before it, as when an item is finished early, it moves on one more step.

**Reason**

- The app used the chosen day of the month and took only the month from the finish date, so "repeat from completion" didn't count from completion. Finishing early could also give back the same due date, so the item never moved on (#84).

**Affects:** new automated tests, `E-016 …`. AT-067 to AT-069 are unchanged.

---

## E-017: Shared text opens the capture dialog, filled in

- **PRD section:** 8.5 (Capture, entry points outside the app)
- **Type:** Clarification
- **Decided by:** FINUSAM, 2026-11-15 (with the M6 wireframes)
- **Status:** Approved, not yet in PRD.md

**Change**

- When text is shared to Sahai from another app, the small capture dialog from E-009 opens over that app, with the shared text already in it. The user can trim or add to it, then tap Save, or Cancel to drop it.
- Save adds it to Capture and closes the dialog, leaving the user where they were, with a short "Saved to Sahai Capture" message. The full app doesn't open.

**Reason**

- Shared text often carries more than the thought, such as a page title and a link. Saving it unseen would fill Capture with clutter, while one extra tap on Save lets the user keep only what matters. It's the same dialog as the widget's, so there's one way to capture from outside the app.

**Affects:** AT-100 (the text lands in Capture after Save in the dialog).

---

## E-018: A repeating item's last completion or skip can be reopened

- **PRD section:** 7 (Complete, Recurring items), 9 (Activity Log)
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-11-07 (the design, in PRD question #86) and 2026-11-20 (in v1, built in M7)
- **Status:** Approved, not yet in PRD.md

**Change**

- A repeating item gets a **Reopen last completion** action, shown with its dates, such as "Done Nov 7, was due Nov 5". Skips get the same action as **Reopen last skip**.
- It's in the Explorer item menu, where normal DONE items are reopened, with a shortcut on the Set-Aside page next to Wake now and Change time. It's not on the Summary. It only appears when there is a completion or skip that can still be reopened.
- Reopening brings back the old due date, so the item shows again with its real due label (for example "2 days overdue"). The next due date is worked out again when the item is really finished.
- Only the latest completion or skip can be reopened, and only until the next occurrence is completed or skipped. There's no time limit.
- The original `completed` or `skipped` event stays in the log. Reopening adds a `reopened` event, the type PRD 9 already uses for a deliberate reopen. Its payload holds the `event_id` of the event it cancels and the due date that was restored. Like every multi-step change, it runs in one transaction.

**Reason**

- PRD 7 says every action can be reversed, but a repeating item never becomes DONE (AT-077), so once the 5-second Undo has passed, a mistaken tick on a bill can't be taken back. Editing Next due doesn't fix it: past dates can't be picked, and the `completed` event would stay uncancelled.
- Using `reopened` keeps the event list short and matches its meaning: a deliberate reopen, not an Undo tap (E-001, E-011).

**Affects:** new tests AT-125 (reopen the last completion), AT-126 (reopen the last skip) and AT-127 (only the latest can be reopened). AT-070 and AT-077 are unchanged.

---

## E-019: One-off items can have a due date, with a reminder

- **PRD section:** 4 (Information Architecture), 7 (Actions & Lifecycle, Notifications), 9 (Activity Log), 10 (Data Model), 14 (Future scope)
- **Type:** Change of scope (moves an item from future scope into v1)
- **Decided by:** FINUSAM, 2026-11-20 (in v1, built in M7, in PRD question #87; the design and its wireframes, M7 frames 19 to 27)
- **Status:** Approved, not yet in PRD.md

**Change**

- Anything that can be ticked off can have one optional due date: projects, tasks, subtasks and one-off stream items. Domains and streams never have one. PRD 4's "It is the only item with a due date in v1" no longer holds.
- The due date is set on the create and edit forms and on the capture's Create form, and cleared with ✕. Days before today can't be picked.
- The card label is the same as a recurring item's (PRD 7): "Due Nov 20", "Due today", "3 days overdue", with the year when the date isn't in the current year. One-off due dates have a calendar mark, and bills keep their repeat mark. Overdue is a label, not a status.
- A due date doesn't change what the Summary shows or its order. It doesn't bring an item onto the Summary or wake it.
- **Remind me:** each item with a due date picks one of On the day (the default), 1 day before, 3 days before, 1 week before, or No reminder. Choices already in the past can't be picked. Reminders arrive at the reminder time setting (default 9:00 AM), like a bill's.
- An early reminder is followed by one on the due day if the item still isn't done. Completing the item removes its label and cancels its reminders. Undo or Reopen brings both back.
- The reminder still arrives when the item is hidden, because an ancestor is set aside or because it is waiting behind an earlier step, as a bill's due-date reminder does (PRD 7). It is the only thing that breaks through: the item stays off the Summary.
- Tapping a reminder opens the item. If it isn't on the Summary, a sheet says why, with Mark done, Change due date and Open in tree. A locked item's sheet has no Mark done (E-007). Reminders due at the same time share one notification, such as "3 items are due". Like other reminders they follow the Notifications setting, are restored after a restart, and may arrive late (E-012).
- A stream item with Repeat on has no separate due date: its schedule's Next due is its due date, as before. Stop repeating still clears the due date (PRD 7, AT-080).
- PRD 9 gains a `due_changed` event, logged when a due date is set, changed or cleared, or Remind me changes. Its payload holds the old and new due dates and the reminder choice, never the item's text.
- PRD 10: `nodes.due_on` holds the date. A new nullable column holds the Remind me choice; it is added by a versioned migration that keeps all existing data.
- PRD 14: "Due dates on one-off items and project tasks" moves out of future scope.

**Reason**

- Setting an item aside isn't a safe stand-in for a deadline. An item that wakes while its domain is still set aside stays hidden and doesn't notify (PRD 7), so a one-off deadline inside a paused domain could pass silently. Only bills got through (AT-079). The owner raised this while testing M4 (#87).
- Letting each item choose when it is reminded covers deadlines that need notice days ahead, such as renewing a passport, while the on-the-day follow-up keeps an early reminder from being the only one.

**Affects:** new tests AT-128 (set and clear a due date), AT-129 (the reminder gets through a set-aside area), AT-130 (an early reminder and the follow-up on the day), AT-131 (due labels, and completing removes them), AT-132 (a due date from a capture) and AT-133 (the `due_changed` event). AT-079 and AT-080 are unchanged.

---

## E-020: Milestone M9 Smart capture comes before the Play release

- **PRD section:** 16 (v1 Milestones), with 8.5 (Capture)
- **Type:** Change of scope (adds a milestone to v1)
- **Decided by:** FINUSAM, 2026-12-07 (the approved M9 plan: the app isn't ready for Play without it)
- **Status:** Approved, not yet in PRD.md

**Change**

- v1 gains a ninth milestone, **M9 Smart capture (v0.9.0)**, built after M8's in-app work and before M8's Play steps:
  - the upload key;
  - the tag-triggered release;
  - the Play testing track;
  - the tester list.

  Those steps wait for M9 and then finish M8's release as v1.0.0.
- **M9 builds:**
  - suggestions for every capture, using Sahai's own on-phone model (E-021);
  - filing on its own at high trust (E-022);
  - What Sahai has learned in Settings (E-023);
  - a "What's on your mind?" start in onboarding.
- **Done when:**
  - a new user can go from an empty app to a filed tree through Capture's suggestions;
  - fixes teach Sahai where things go;
  - the M9 acceptance tests (AT-134 to AT-144) pass.
- **Wireframes:** PRD 16's rule that wireframes are approved before a milestone starts is waived for M9. The approved plan describes the screens instead.
- **Onboarding (PRD 8.1):**
  - Welcome's main button is now "Tell Sahai what's on your mind": one box for everything, saved as a capture, after which the Capture tab opens with Sahai's cards. Onboarding counts as done.
  - The four steps stay as "Set it up step by step", unchanged, so AT-105 to AT-108 still hold.
  - "Future AI features are described in Settings › About, not in onboarding" no longer holds for this feature.

**Reason**

- The owner wants Sahai to start empty and build each person's structure from what they type, learning from every fix. Releasing without it would mean asking testers to learn the manual Create flow first.

**Affects:** new tests AT-134 to AT-144. AT-105 to AT-108 are reached through "Set it up step by step".

---

## E-021: Capture suggests where things go, with Sahai's own model on the phone

- **PRD section:** 8.5 (Capture), 11 (Phase 2: BYOK AI), 1 (Summary & Philosophy), 14 (Non-goals & Future scope)
- **Type:** Change of scope (brings Phase 2's AI parsing into v1, done on the phone)
- **Decided by:** FINUSAM, 2026-12-07 ("I want to use my own model"; decision record 0011)
- **Status:** Approved, not yet in PRD.md

**Change**

- **What a capture shows.** Each capture is split into items: lines, bullets, ";", "and then", "also", and a comma or "and" before a to-do verb. Under the capture, each item gets a card proposing:
  1. a domain;
  2. a project or stream inside it;
  3. for a task that belongs to an open task, that parent task.

  Any level can be **new**. A new level's chip has a dashed outline and a "New" label, and nothing is made until the user accepts.
- **The model.** Proposals come from Sahai's own placement model, written in plain Dart and run on the phone. There is no network, no API key and no model file. It uses, in order:
  1. the user's rules (E-023);
  2. a per-user word model built from the tree and from every past correction;
  3. on an empty tree, the starter domains Work, Personal, Family, Health and Money as hints.

  An existing domain with a starter's name or synonym is used instead of making a near-duplicate.
- **The card.** Each card has:
  - chips that open a picker with the existing places and "New…";
  - Accept, Dismiss and Rename, each with Undo;
  - Accept all when a capture has several items;
  - "Looks like X, already there" with **Skip it** when a likely duplicate exists.
- **When the capture leaves.** Once every item of a capture is filed, dismissed or skipped, the capture leaves the list, as Remove does. Undo brings it back.
- **The manual flow stays.** Create, "Remove this capture?", Edit and Delete work as before (AT-097 to AT-104).
- **Phase 2 still has BYOK AI** (PRD 11) for planning and voice. For this feature, the on-phone model replaces it, so v1 stays fully offline (CLAUDE.md, PRD 3).

**Reason**

- The task is narrow: split a thought into items, then relate each to what's already in the tree. A small model of the user's own choices does that without sending anything off the phone or asking for a key.
- **PRD 11's "propose, never commit" still holds.** Proposals are cards the user accepts or edits. The one exception is in E-022.

**Affects:** new tests AT-134 (cards and Accept), AT-135 (Undo), AT-136 (Dismiss and Skip it), AT-138 (past corrections teach), AT-140 (chips and picker), AT-141 (Accept all) and AT-143 (onboarding's start). AT-097 to AT-104 are unchanged.

---

## E-022: Sahai files on its own where it has earned trust, with Undo

- **PRD section:** 11 (Propose, never commit), 8.6 (Settings), 1 (AI is non-destructive)
- **Type:** Exception
- **Decided by:** FINUSAM, 2026-12-07 (trust per domain, 90% or more over at least 10, files automatically with Undo)
- **Status:** Approved, not yet in PRD.md

**Change**

- **Trust per domain** is the share of its last 20 placements that the user accepted as suggested:
  - accepted unchanged, or filed on its own and not undone, count for it;
  - edited, or filed and then undone, count against it;
  - dismissed and skipped items don't count.
- **When Sahai files on its own.** A domain with at least 10 counted placements and 90% or more of them right is trusted. When a capture is saved in the app, any item Sahai would place in a trusted domain is filed at once. A snackbar names the place ("Filed in Work › Website relaunch") and offers Undo.
- **When it never does.** Sahai never files on its own when:
  - a level would be new;
  - the item looks like one already there;
  - the setting is off.

  In those cases the card stays.
- **The switch.** Settings › What Sahai has learned has "File on its own when sure". It is on by default.

**Reason**

- Once Sahai is reliably right somewhere, asking every time is the friction the feature exists to remove.
- Undo, the existing-places-only rule and the switch keep it non-destructive, as PRD 1 asks.

**Affects:** new test AT-137.

---

## E-023: What Sahai learns is stored on the phone and can be forgotten

- **PRD section:** 9 (Activity Log), 10 (Data Model), 8.6 (Settings), 3 (Storage)
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-12-07 (the correction log, rules and aliases in the M9 plan)
- **Status:** Approved, not yet in PRD.md

**Change**

- **PRD 10, schema version 4.** A versioned, additive migration adds:
  - **`corrections`:** one row per suggestion handled, with the item's text, the suggested path, the final path, the changed fields, the outcome (accepted, edited, dismissed, duplicate, auto_filed or undone), the nodes it made and the time;
  - **`capture_rules`:** keyword rules ("text with Aslam goes to Work › Freelance") and aliases ("a new 'Office' means Work"), learned or added by the user. They point at nodes by id, so renames and moves keep them working, and a rule for a deleted node is ignored;
  - **`settings.auto_file`.**
- **What a fix teaches.**
  - Moving an item to another domain or project turns a distinctive word in it into a keyword rule: a capitalised name, or a long word Sahai hasn't seen.
  - Renaming a suggested new place, or swapping it for an existing one, records an alias.
  - Undo removes what that fix taught.
- **PRD 9** gains `suggestion_accepted`, `suggestion_edited`, `auto_filed`, `suggestion_dismissed` and `suggestion_undone`. Their payload holds ids and changed field names only, never the capture's text.
- **Settings › What Sahai has learned** shows:
  - the switch (E-022);
  - how sure Sahai is in each domain;
  - every rule, each of which can be switched off, deleted with Undo, or added by hand;
  - **Forget what Sahai learned**, which asks first. It soft-deletes all corrections and learned rules, and keeps the rules the user added.
- **The privacy policy** gains a Smart capture section saying the model runs on the phone and what it keeps.
- **Backup.** Corrections live in the same database as captures, so Android's own backup covers them, as for all other data (PRD 3).

**Reason**

- Learning needs the history of what the user chose.
- Keeping it on the phone, out of the activity log's payloads and erasable on request keeps PRD 3's and CLAUDE.md's privacy rules.

**Affects:** new tests AT-139 (a fix teaches a rule that survives renames), AT-142 (What Sahai has learned) and AT-144 (no text in the log). AT-012 covers the migration from version 3 to 4.

---

## E-024: Milestone M10 People, connections and voice; connections steer Smart capture

- **PRD section:** 16 (Milestones), 8.5 (Capture), 8.6 (Settings), 10 (Data Model)
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-12-08 ("go with the bug fixes, connections… go for these things now")
- **Status:** Approved, not yet in PRD.md

**Change**

- **M10 "People, connections and voice" (v0.10.0)** comes after M9 and before the Play release (M8's remaining steps). As for M9, its screens are described in the plan (`docs/plans/0012-m10-connections-and-voice.md`) instead of separate wireframes.
- **A connection** is a name Sahai knows, usually a person: the name, what they are to the user (optional, such as "father"), other names (such as "Dad"), and one or more places (domains, projects, streams or tasks), linked by id. Example: Sameer · father → Family, and Business › Investor relations.
- **How it steers.** Text that names a connection, by its name, another name or what they are to the user (with the usual words for it: "dad" for a father), makes each of its places likelier. The other words choose between them. A keyword rule for a name with two or more places gives way to the connection.
- **How Sahai learns them.** When an item is filed from a card, a capitalised name in it (not the first word, not a month, verb or place name) becomes a learned connection linked to where the item went, or gains that place if it isn't linked there yet. Undo on that card takes back what it taught.
- **Editing.** Settings › What Sahai has learned lists every connection. Each can be added, edited (name, what they are, other names, places), switched off, or deleted with Undo. Anything the user changes becomes theirs and survives "Forget what Sahai learned".
- **The card** says which connection steered it ("Because of Sameer"), and its place picker lists that person's places first.
- **Out of scope:** links between people, and reading the phone's contacts (which would need a new permission).

**Reason**

- The owner organises around people as much as projects. One person belongs to several parts of life, which a one-place keyword rule can't hold.

**Affects:** new tests AT-145 (a person in two places), AT-146 (what they are to you finds them), AT-149 (learned, edited and undone).

---

## E-025: Connections stay on the phone and out of the activity log

- **PRD section:** 3 (Storage), 9 (Activity Log), 10 (Data Model)
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-12-08 (with E-024)
- **Status:** Approved, not yet in PRD.md

**Change**

- **PRD 10, schema version 5.** A versioned, additive migration adds `connections`, `connection_places` and `speech_fixes` (E-026). Nothing existing changes.
- Names and relations live only in the database on the phone, covered by Android's own backup like all other data. No activity log event holds them.
- "Forget what Sahai learned" also removes learned connections, learned links and learned speech fixes, and keeps everything the user added or edited.
- The privacy policy says so.

**Reason**

- Names of family members are personal data. PRD 3 and CLAUDE.md keep all data on the device.

**Affects:** AT-012 covers the migration from version 4 to 5; AT-149.

---

## E-026: Speaking a capture with the phone's own speech recognition, and fixing what it mishears

- **PRD section:** 8.5 (Capture), 8.6 (Settings), 3 (Platform and storage), 13 (Non-functional requirements)
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-12-08 ("also use the android STT with it and fixing of STT errors like SEO vs SIO… it needs to be able to be edited by the user")
- **Status:** Approved, not yet in PRD.md

**Change**

- **A microphone button on the Capture tab** turns speech into text with Android's **on-device** speech recogniser only (`SpeechRecognizer.createOnDeviceSpeechRecognizer`, Android 12 and later). Audio is never sent anywhere and Sahai never stores it. Where the phone has no on-device recogniser, the button isn't shown.
- **New permission: `RECORD_AUDIO`,** approved by the owner on 2026-12-08. It is asked for the first time the button is tapped. There is still no `INTERNET` permission.
- **Speech fixes.** A fix turns words the recogniser gets wrong into what the user meant ("S I O" → "SEO"). Fixes are made to recognised text as it arrives, and the screen says which were made, each with Undo.
- **Learning.** When the user edits dictated text before saving, swapped words that sound like the originals (the same letters, or close spelling) become learned fixes. A rewrite ("call" → "email") teaches nothing. A snackbar says what was learned, with Undo.
- **Editing.** Settings › What Sahai has learned lists every fix. Each can be added, edited, switched off, or deleted with Undo.
- The names Sahai knows (places, connections, fixes) are passed to the recogniser as hints, on the phone.

**Reason**

- Speaking is the fastest way to empty one's head, which is what Capture is for. Recognisers mishear names and acronyms the same way every time, so a fix learned once keeps paying off.

**Affects:** new tests AT-147 (fixes made), AT-148 (fixes learned), AT-150 (speaking a capture, on the phone).

---

## E-028: Join and Split on suggestion cards, learned and undoable

- **PRD section:** 8.5 (Capture), 8.6 (Settings)
- **Type:** Addition
- **Decided by:** FINUSAM, 2026-12-08 ("'Call mom and ask her about dinner' may split wrongly - need a fix for this", then "Proceed" on the plan that adds Join and Split to the cards)
- **Status:** Approved, not yet in PRD.md

**Change**

- **"Join with the one above"** on a card makes it one item with the card before it, when Sahai's splitter cut them apart. Pieces on separate lines are never joined: the user separated them.
- **"Split into two…"** on a card shows its words; the user taps the word the second item starts with.
- **Sahai learns from both.** A join is kept as a rule for the two pieces' lead words (the first word that isn't filler such as "also I need to"): "call … tell …" stays together from then on. A split after "and", "also", a comma or a full stop is kept as a word that starts a new item; a split anywhere else is kept for those exact words. When a join and a split disagree, the newer one wins.
- **Undo** on the snackbar takes the rule back. Settings › What Sahai has learned lists them under "How captures are split", where each can be changed, switched off, or deleted with Undo. "Forget what Sahai learned" clears the learned ones and keeps the ones the user changed.
- They are stored as two new rule kinds in the existing `capture_rules` table, with no place, so the schema doesn't change.

**Reason**

- No set of rules splits every brain dump right ("Call mom and also I need to tell her about dinner" is one item; "Call mom and pay rent" is two). The user's own fixes should stick. M11 replaces the built-in rules with an on-phone language model; these rules stay as the user's corrections on top.

**Affects:** new tests AT-151 (Join), AT-152 (Split).

