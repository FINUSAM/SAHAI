# Decision records

A decision record captures a significant technical decision: what was decided, why, and what else was considered. It's useful later, when someone asks "why did we do it this way?"

## When to write one

- Choosing a framework, package, database or architecture pattern
- Adding a dependency or Android permission (after the owner approves it)
- Any choice that's hard to reverse, or that future work will depend on

## How

1. Copy [`0000-template.md`](0000-template.md) to `NNNN-short-title.md`, using the next free number (e.g. `0001-state-management.md`).
2. Fill it in and add it in the same PR as the change it describes.
3. Don't rewrite accepted records. If a decision changes, write a new record and mark the old one **Superseded by NNNN**.

## Index

| # | Title | Status |
|---|---|---|
| [0001](0001-architecture-and-engine.md) | Layered architecture with a pure Dart visibility engine | Accepted |
| [0002](0002-database-drift-sqlite.md) | drift on SQLite for storage and migrations | Accepted |
| [0003](0003-state-management-and-navigation.md) | Riverpod for state, go_router for navigation | Accepted |
| [0004](0004-time-and-clock.md) | Injected clock, UTC storage and one logical-day function | Accepted |
| [0005](0005-notifications.md) | Plan notifications ahead with the engine, using flutter_local_notifications | Accepted |
| [0006](0006-no-group-setting.md) | Store "No group" as a fixed value in `nodes.group_id` | Accepted |
| [0007](0007-capture-widget-and-share.md) | The capture dialog is a small Flutter screen; the widget and share target are plain Android | Accepted |
| [0008](0008-onboarding-practice-copy.md) | The onboarding practice runs the real screens on a temporary in-memory copy | Accepted |
| [0009](0009-compaction-keeps-reopenable-events.md) | Log compaction keeps the events Reopen still needs | Accepted |
| [0011](0011-smart-capture-own-model.md) | Smart capture uses Sahai's own learner on the phone, in plain Dart | Accepted |
| [0012](0012-connections-and-on-device-speech.md) | Connections steer Smart capture; speech uses the on-device recogniser with Sahai's own fixes | Accepted |
| [0013](0013-on-phone-language-model.md) | A small language model on the phone decides where a capture splits | Proposed |
