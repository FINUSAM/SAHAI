# Changelog

All notable changes to Sahai are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Each v1 milestone is released as a minor version (M1 = v0.1.0 through M8 = v0.8.0),
followed by v1.0.0 for the public release.

## [Unreleased]

### Added
- M10 People, connections and voice, part 3 (voice), version 0.10.0:
  - A microphone in the Capture box, shown where the phone has Android's on-device speech
    recogniser (Android 12 and later). Audio never leaves the phone, and Sahai never keeps it.
  - `RECORD_AUDIO` is the one new permission (E-026), asked the first time it is tapped.
  - Speech fixes are made as the words arrive, with Undo. Correcting what was heard before
    Save teaches new fixes, with Undo.
  - Names Sahai knows go to the recogniser as hints.
  - The privacy policy has a "Speaking a capture" section, and says that names stay on the
    phone.
  - Test sheet rows AT-145 to AT-152.

  - What Sahai has learned lists **People and connections**. Add a person, say what they are
    to you and their other names, give them places, switch them off, or delete them, each
    with Undo.
  - It also lists **How captures are split** and **Speech fixes**, each of which can be
    changed, switched off, or deleted with Undo, and speech fixes can be added.
  - A suggestion card says which person steered it ("Because of Sameer"), and that person's
    places come first in the domain and project pickers.
  - **Join and Split** on the cards (E-028): "Join with the one above" and "Split into two…",
    each with Undo. Sahai learns from both, so "Call mom. Also I need to tell her about
    dinner" can stay one item from then on.
  - A lone lowercase "i" in a suggested title becomes "I".
- M10 People, connections and voice, part 1 (engine): Sahai knows names and the places they
  belong to ("Sameer · father → Family, Business › Investor relations"). Naming one, or what
  they are to you ("dad"), makes their places likelier, and the other words choose between
  them. Names in filed items are learned as connections, and the card's Undo takes them back.
  Speech fixes ("S I O" → "SEO") are made and learned in plain Dart. Schema 5 adds
  `connections`, `connection_places` and `speech_fixes` (E-024 to E-026, decision record
  0012). "Forget what Sahai learned" now clears learned connections and speech fixes too.
- Approved M8 Release prep wireframes in `docs/design/m8-release/` (10 frames): the three icon
  options with B (the S in a tick circle) chosen, the start-up screens, About's Privacy policy
  row, the in-app privacy policy, and the Play feature graphic, screenshots and listing text;
  the choices made with them; the M8 plan in `docs/plans/0010-m8-release.md`.
- The final app icon (M8 frame 1): the S inside the tick circle, off-white on teal, with the
  same shapes as the themed-icon layer. About and the onboarding Welcome screen show it as the
  app's logo.
- Branded start-up screens (M8 frames 4 and 5): icon B on teal with the SAHAI wordmark at the
  bottom on Android 12 and newer, and the wordmark centred on teal on Android 8 to 11, in light
  and dark mode. The wordmark is a vector drawn by hand to match the brand logo.
- A Privacy policy row in About (M8 frames 6 and 7, AT-122) that opens the full policy inside
  the app, readable offline: what Sahai stores, that nothing leaves the phone except Android's
  own backup, what Send feedback does, and how to remove the data.
- Smart capture engine (M9, decision record 0011), with no screen yet. Sahai's own placement
  model in plain Dart on the phone: it splits a capture into items, proposes domain → project
  or stream → parent for each (any level can be new), checks for likely duplicates, and learns
  from every accept, fix and Undo through keyword rules, aliases and a per-user word model.
  Trust per domain decides when it may file on its own. Database schema 4 adds the
  `corrections` and `capture_rules` tables and the `auto_file` setting, with migration tests.
- Smart capture cards (M9). Under each capture, one card per piece:
  - a chip for the domain, the project or stream, and the parent task, each opening a picker
    with "New…". A level Sahai would make is dashed and marked New;
  - Accept, Dismiss and Rename, with Undo;
  - "Accept all" when a capture has several pieces;
  - "Skip it" when the item looks like one already there.

  When Sahai is trusted in a domain, saving a capture files it on its own, with Undo. Settings
  has a new screen, "What Sahai has learned": the switch for filing on its own, how sure Sahai
  is in each domain, its rules (switch off, delete or add one), and "Forget what Sahai
  learned".
- A quicker start (M9, E-020). Welcome's main button is now "Tell Sahai what's on your mind": one
  box for everything, saved as a capture, after which Capture opens with Sahai's cards. The four
  guided steps stay as "Set it up step by step".
- The privacy policy has a Smart capture section: the model runs on the phone, and it keeps what
  it learned in the same database. The policy is now version 0.9.0.
- `tool/suggest_eval.dart` replays a private file of real captures (in `private/`, which git
  ignores) and reports how often Sahai's first guess was right.
- M9 docs: PRD_Edits E-020 to E-023, acceptance tests AT-134 to AT-144 with an M9 line in the
  sheet's summary, tech plan 4.8, and plan `docs/plans/0011-m9-smart-capture.md`.

### Changed
- Version 0.9.0+9. M9 Smart capture comes before M8's Play release (E-020), so the
  milestones are listed as nine.

### Fixed
- Smart capture's rules, trust and finished pieces now update on screen as they change. They
  had shared one database stream with the tree, so they only refreshed when an item changed.
- Smart capture's acceptance tests are numbered from AT-134; AT-125 to AT-133 were already
  M7's.
- A name with "'s" ("Sameer's") now matches keyword rules and connections for that name.
- Undo on a suggestion card now takes the item out of the capture's "items made" count too.
  It used to keep saying "1 item made" after the item was gone. Found on the Samsung.

## [0.7.0] - 2026-12-02 (M7 Polish and safety)

### Added
- Onboarding on first install (M7 frames 1 to 9): name one or two areas, add a real project
  with its first task and two subtasks, see the Summary show only the first, then practise
  ticking off with Undo, setting aside and Wake now on a temporary copy that is thrown away, so
  nothing is saved (decision 0008). Skip on every step keeps what was made. Replay onboarding in
  Settings adds new items next to the existing ones.
- The full Settings screen (M7 frames 10 to 13): editable set-aside preset times with Reset to
  defaults, Day starts at (midnight to 6 AM), the default Show before due and the Reminder time
  for recurring items. The Summary, presets and reminders pick up a change at once.
- About Sahai (version, where the data lives, what's coming, open-source licences) and Send
  feedback, which opens the email app with only the address and subject filled in.
- Android Auto Backup: the database and its write-ahead log go to your own Google account and
  come back on a reinstall or a new phone; caches, the pre-migration copies and SQLite's `-shm`
  file are left out. The log is folded into the database each time the app goes to the
  background.
- Settings' Backup section (M7 frames 10 and 14) shows the size of the data on the phone
  against 20 MB, and above 20 MB warns that Android's backup may stop (AT-112).
- Log retention: activity older than 12 months becomes daily totals in the new
  `event_daily_summaries` table at app start (PRD 9, E-004, AT-113). The latest completion or
  skip of each repeating item is kept so it can still be reopened (decision 0009).
- Reopen last completion and Reopen last skip for repeating items, in the Explorer menu and the
  Set-Aside page's sheet, with their dates ("Done Nov 7, was due Nov 5"). The old due date
  comes back and the log records a `reopened` event (E-018, AT-125 to AT-127, #86).
- Due dates on one-off items (E-019, #87): projects, tasks, subtasks and one-off stream items get
  a Due date row on the create and edit forms and the capture's Create form, with a date
  picker (days before today greyed, ✕ to clear) and Remind me: On the day, 1 day, 3 days or
  1 week before, or No reminder, each with its date (M7 frames 19 to 22, 27). The label reads
  "Due Nov 20", "Due today" or "3 days overdue" with a calendar mark on the Summary and in
  the Explorer, and goes when the item is done (frames 23, 24). A due date never hides an item
  or brings one onto the Summary. Every change logs `due_changed`, without the text
  (AT-128, AT-131 to AT-133).
- Due-date reminders at the Reminder time: the early one chosen and one on the due day, which get
  through a set-aside area or an earlier step, share a notification when due together and stop
  once done. Tapping one for an item the Summary hides opens a sheet that says why, with Mark
  done (not when locked), Change due date and Open in tree (frames 25, 26, AT-129, AT-130).
- An accessibility pass over every screen at normal size and the largest font: labelled buttons,
  48 dp tap targets and nothing cut off, all passing without changes (AT-116, AT-117). Both drag
  gestures have button alternatives.
- Tests for set-aside times across time zones (AT-118) and for a change and its log event being
  saved together or not at all (AT-119), and the AT-114 speed check with 10,000 items, which runs
  on the phone in profile mode at close-out.
- Approved M7 Polish and safety wireframes in `docs/design/m7-polish/` (18 frames): onboarding
  with a practice step that saves nothing, the full Settings screen, editable preset times,
  Day starts at, the 20 MB backup warning, About, Replay onboarding, Send feedback and the
  largest font; the choices made with them; the M7 plan in `docs/plans/0009-m7-polish.md`.
- PRD edit E-018 (a repeating item's last completion or skip can be reopened) and acceptance
  tests AT-125 to AT-127 for it. Due dates on one-off items (#87) are in M7 too, after a design
  step of their own.
- Approved wireframes for due dates on one-off items (#87) in `docs/design/m7-polish/`
  (frames 19 to 27): the Due date row, the date picker, the Remind me choices, due labels on
  the Summary and in the Explorer, the reminders and the hidden-item sheet, and the capture's
  Create form; the choices made with them; PRD edit E-019 and acceptance tests AT-128 to
  AT-133. Plan 0009 now lists PR 3's #87 steps.

### Changed
- Database version 3 adds the `event_daily_summaries` table and a `due_reminder` column on
  `nodes` for #87. It only adds: every existing row is kept, and the database is copied first
  as before.
- Due dates outside the current year show the year, such as "Due Mar 15, 2028", on cards, in
  the Explorer, on the Repeat form, in the Done and Skipped messages and in reminders (#85).
- The Exact reminders hint now says reminders can arrive up to about an hour late (E-012).
- The version is 0.7.0+7.
- `tool/generate_test_matrix.py` lists tests added later under their own milestone, counts the
  total itself, and now includes the notes and PRD-edit rows that had been added to the matrix
  by hand, so regenerating no longer loses them. The matrix totals are corrected.

### Fixed
- The docs and `integration_test/speed_test.dart` said `flutter drive` doesn't uninstall the
  app. It does, which deleted the owner's recent items on the phone. The profile-mode speed
  check now runs only on a spare phone or an emulator, and any test install on a phone with
  real data comes after `adb shell bmgr backupnow com.finusam.sahai`.
- Four tests that failed on the phone: rows under the real keyboard are now scrolled into view
  before they're tapped (AT-090, AT-130, AT-132), and the time picker helper works when the
  phone uses the 24-hour clock (AT-109). On a phone the tests also wait for the keyboard to
  finish sliding in before they scroll, and AT-132 scrolls back to the Remind me line after the
  keyboard returns; the full on-phone suite then passes 212 of 212.
- The tech plan and plan 0009 wrongly said the M2 engine benchmark was never built;
  `tool/benchmark.dart` has existed since M2.

## [0.6.0] - 2026-11-20 (M6 Capture)

### Added
- Approved M6 Capture wireframes in `docs/design/m6-capture/` (17 frames) and the choices made with
  them; PRD edit E-017 (shared text opens the capture dialog, filled in); the M6 plan in
  `docs/plans/0008-m6-capture.md`.
- Decision 0007: the capture dialog outside the app is a small Flutter screen, opened by a plain
  Android widget and a text share target, with no packages and no new permissions (from the
  widget and share spike, checked on the phone).
- M6 Capture tab (PR 1 of M6): a box at the top that grows as you type, where Enter starts a new
  line and Save saves; captures newest first, each with its date and time and its first 3 lines;
  a menu with the whole text, Create an item, Edit (keeps the captured time) and Delete with Undo.
  Create an item from a capture: pick what to make, where it goes (only places it can go, with
  their path and a search box), then the title, notes, Context group and Repeat; then Remove the
  capture, with Undo, or Keep it to make more, shown as "N items made". `captured` and `converted`
  events in the activity log; the `captured` event records where a capture came from, never its
  text.
- M6 home-screen widget and share target (PR 2 of M6): a "Capture a thought" widget, and Sahai in
  the share sheet for text. Both open a small capture dialog over whatever is on screen, the shared
  text already in it, without opening the full app; Save adds it to Capture and shows "Saved to
  Sahai Capture". No new packages or permissions.

### Changed
- The app and the capture dialog share one database connection (decision 0007). Nothing changes
  on disk.

### Fixed
- The capture dialog's keyboard test now also runs on a phone: there it checks the box gets focus,
  since the real keyboard can't be read. On a computer it still checks the keyboard as well.

### Removed
- The "Coming in M6" placeholder on the Capture tab.

## [0.5.0] - 2026-11-15 (M5 Groups and order)

### Added
- Approved M5 Groups and order wireframes in `docs/design/m5-groups/` (14 frames) and the choices
  made with them; the M5 plan in `docs/plans/0007-m5-groups.md`.
- M5 groups and order engine (PR 1 of M5, no screens yet): context groups that can be created,
  renamed, given an icon, put in order and deleted with Undo; a group set on any node, inherited
  down the tree, with "No group" to override it (E-013); a deleted group counts as unset (E-014);
  saved Summary positions per project, stream and recurring item, so the next card takes the same
  place and a card that changes group goes to the end; moving cards within and between groups, with
  Undo; `reordered` and `group_changed` in the activity log, including Explorer reorders (E-015).
- M5 screens (PR 2 of M5): the Summary in groups, with a header per group and No group last
  (headers only once a group has cards); press and hold a card to drag it to another place or
  group, with empty groups shown as places to drop it, auto-scroll near the edges, and "Moved to"
  with Undo; Context group, Move up, Move down and the card's position in its sheet, so nothing
  needs dragging; a group picker with "Same as", No group and New group; a Context group row in
  every create and edit form; the group on Explorer rows where it's set, and in the item menu;
  Settings › Context groups, to make, rename, give an icon, put in order and delete groups, with
  Undo.

### Changed
- Version 0.5.0+5 for the phone check.
- PRD edits E-013 to E-015: "No group" can override an inherited group; what deleting a context
  group does; every order change is logged, in the Explorer too.

### Fixed
- An item repeating from completion could come back with the same due date when finished early, so
  it never moved on (#84). The next due date is now always after the one finished. Monthly and
  yearly items repeating from completion count from the day they're finished, so finishing on Nov 5
  gives Dec 5, and the form no longer asks for their day or month (E-016).
- Four repeat-form tests failed on the phone but passed on the computer. The phone's keyboard opens
  with the new-item form, and the tests then couldn't reach a menu choice or row without scrolling.
  The tests now simulate the keyboard and scroll as a person would. The app itself didn't change.

## [0.4.0] - 2026-11-07 (M4 Recurring items)

### Added
- Approved M4 Recurring items wireframes in `docs/design/m4-recurring/` (11 frames) and the choices
  made with them; the M4 plan in `docs/plans/0006-m4-recurring.md`.
- M4 recurrence engine (PR 1 of M4, no screens yet): daily, weekly, monthly and yearly schedules
  with intervals, month-end handling and repeat from the due date or the completion date; show
  times and due labels in logical days; recurring cards appear at their show time and wait on the
  Set-Aside list until then (E-005); complete, skip and stop repeating, each with Undo, logged with
  the due date; the new log events `skip_undone`, `repeat_stopped` and `repeat_restored` (E-011); a
  full simulated month of the four PRD 7 bills in the tests.
- M4 screens and reminders (PR 2 of M4): a Repeat switch and schedule fields in the stream item
  forms, with the next due date filled in and editable; a due line on Summary cards, overdue in
  bold; the schedule, Skip this occurrence and Stop repeating in the card sheet, each with Undo;
  "Done. Next due Dec 5" after completing; waiting bills on the Set-Aside page with their due date;
  a repeat mark and "Monthly · due Dec 5 · back Dec 2" in the Explorer. Recurring reminders at
  9:00 AM on the show day and the due day, named or grouped; the due-day one fires even inside a
  paused domain, and tapping it opens the item with a note saying why it isn't on the Summary.

### Changed
- Version 0.4.0+4.
- The Reminders notification channel and the Notifications setting now mention recurring items.
- PRD edit E-012: reminders may arrive late, usually within an hour, not "a few minutes".

### Fixed
- A recurring reminder Android hadn't delivered yet was lost if the app opened after its time (#77).
  It now shows at once when its item isn't on the Summary, such as a bill in a paused domain.

## [0.3.0] - 2026-11-06 (M3 Set aside)

### Added
- Approved M3 Set aside wireframes in `docs/design/m3-set-aside/` (14 frames) and the choices made
  with them; the M3 plan in `docs/plans/0005-m3-set-aside.md`.
- M3 set-aside engine (PR 1 of M3, no screens yet): the logical day ("Day starts at", default
  4:00 AM) and the four presets, with past ones hidden; the scope choices for each card type;
  Set aside, Change time and Wake now actions, logged as `set_aside` and `woke` events; automatic
  wakes logged with their wake time, and items that came back while the app was closed logged as
  `surfaced` at that time (E-002); the Summary recomputes on start, on resume and when the next item
  wakes; settings read with the PRD defaults.
- M3 screens (PR 2 of M3): a clock on every Summary card and Set aside in its sheet open the
  set-aside picker, with the scope dropdown, the presets showing their real times, Custom date and
  time (past times refused) and Remind me; a "Set aside until …" snackbar with Undo. The Set-Aside
  tab lists everything set aside, grouped Today, Tomorrow and Later, with time remaining, what each
  hides, Wake now, Change time and Open in tree. The Explorer marks set-aside nodes ("Back …"),
  greys what they hide, and offers Set aside…, Wake now and Change set-aside time.
- M3 reminders (PR 3 of M3): a notification when set-aside items come back, named for one item
  ("Draft homepage is back", with its path) or grouped for several at the same moment; none for
  Remind me off or items still hidden. Tapping one opens the Summary with the card highlighted.
  Notification permission is asked at the first set aside, never at launch. Reminders are replanned
  after every change and on resume, and restored after a phone restart. A Settings screen with
  Notifications and Exact reminders.
- Packages `flutter_local_notifications` 22.3.3 and `timezone` 0.11.2; Android library desugaring
  (`desugar_jdk_libs` 2.1.4); permissions `POST_NOTIFICATIONS`, `VIBRATE`, `RECEIVE_BOOT_COMPLETED`
  and `SCHEDULE_EXACT_ALARM`.

### Changed
- Version 0.3.0+3.
- The on-phone test suite leaves out `summary_refresher_test.dart`: its time skips are real waits of
  hours on a phone. CI still runs it on every PR.
- The on-phone test command is now `flutter test integration_test --no-uninstall`, with a warning in
  the README: without the flag, the run uninstalls the app and deletes its data on the phone.

## [0.2.0] - 2026-11-04 (M2 Core loop)

### Added
- M2 screens (PR 2 of M2): the Summary is the start screen, showing one card per project and
  stream in tree order with its type, path and sign-off or empty-project hint; a checkmark on
  each card with a 5-second "Done: …" Undo snackbar (also in the Explorer); a card sheet with
  path chips, notes, Mark done and Open in tree, which opens the Explorer at the item with its
  ancestors expanded and the row highlighted for a moment; the Explorer's Reopen line names the
  DONE ancestors it will reopen. Version 0.2.0+2.
- M2 engine (PR 1 of M2): the Summary visibility rules (PRD 6) as a pure Dart engine, with the
  card kinds, sign-off and empty-project hints, and `nextChangeAt` for M3; Undo after completing
  (`completion_undone`, E-001); `surfaced` events written in the same transaction as the change
  that caused them; schema v2 with the `summary_visible` table and the first generated migration
  test (v1 → v2); `tool/benchmark.dart` for the 10,000-item check.
- Approved M2 Summary wireframes in `docs/design/m2-summary/` (10 frames) and the choices made with them.

### Changed
- App icon: an S monogram in the brand colours (off-white on teal) as an adaptive icon with a
  themed-icon layer, replacing the Flutter logo. The app theme is now seeded with the brand teal
  instead of Material indigo. Brand files live in `docs/design/brand/`. Placeholder until the M8
  brand work.
- Auto Backup will include the database's `-wal` file as well as the main file, so a backup is
  complete even if the app was killed before checkpointing (tech plan §5, §8; decision 0002).
- PRD edits E-009 (the v1 home-screen widget opens a text-capture dialog) and E-010 (the Phase 2
  widget records voice; captures list transcriptions and AI proposals with Accept, Fix, Edit, Discard).

## [0.1.0] - 2026-10-30 (M1 Foundations)

### Added
- M1 Explorer: bottom tabs (Summary, Set-Aside and Capture show what is coming), a Settings
  gear, and the Explorer tree from the approved wireframes: add only valid child types, create
  and edit with notes, mark done and reopen, a lock on locked tasks, reorder with drag or arrows,
  move to another parent, and delete with a 5-second Undo. Works with TalkBack and large text.
- PRD edit E-008: adding or moving TODO work into a DONE item reopens it.
- Widget tests for the Explorer, and `integration_test/` to run them on a phone.
- M1 foundation: Flutter Android project (`com.finusam.sahai`, Android 8.0+, target API 36)
  with pinned packages; database schema v1 with a pre-migration backup; tree rules for
  node types and locked tasks; node actions (create, edit, reorder, move, delete with
  undo, mark done, reopen) that each write one activity log event; CI with a check that
  the release APK has no network permissions; test matrix and AT coverage tools.
- PRD (`docs/PRD.md`) and acceptance test sheet (`docs/tests/Sahai_Acceptance_Tests_v1.xlsx`).
- `docs/PRD_Edits.md` for owner-approved PRD changes: E-001 to E-006 (undo logging, surfaced time,
  cascade delete, log summaries table, bills on the Set-Aside page, English-only).
- Technical plan (`docs/tech-plan/README.md`) and acceptance test matrix.
- Decision records 0001–0005 (accepted 2026-10-30).
- Approved M1 Explorer wireframes in `docs/design/m1-explorer/`, and PRD edit E-007 (locked tasks
  can't be marked done in the Explorer).
- Development machine setup steps in `README.md`.
- Repository foundations: `CLAUDE.md` working rules, `README.md`, `CONTRIBUTING.md`
  (git workflow and definition of done), and this changelog.
- `docs/` structure: PRD and acceptance test placeholders, plans, design,
  decision records (with template) and technical plan.
- GitHub pull request template, issue templates (bug report, change request,
  PRD question) and `CODEOWNERS`.
- `.gitignore`, `.gitattributes`, `.editorconfig` and a proprietary `LICENSE`.

### Removed
- Unused Vite/React starter files from the initial commit.
