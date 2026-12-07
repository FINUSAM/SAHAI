import 'package:drift/drift.dart';

// Schema v1 (PRD 10, PRD_Edits E-003 and E-005, tech plan section 5).
// Moments are stored as UTC milliseconds since the epoch in INTEGER columns;
// due dates are local calendar dates as 'YYYY-MM-DD' text. Every table keeps
// created_at, updated_at and is_deleted so it is ready for sync (PRD 3).

/// All six node types in one table.
@DataClassName('NodeRow')
@TableIndex(
  name: 'nodes_parent_status_deleted',
  columns: {#parentId, #status, #isDeleted},
)
@TableIndex(name: 'nodes_snooze_until', columns: {#snoozeUntil})
class Nodes extends Table {
  TextColumn get id => text()();
  TextColumn get parentId => text().nullable()();
  TextColumn get type => text()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// 'todo' or 'done'; null for domains and streams.
  TextColumn get status => text().nullable()();
  IntColumn get sortOrder => integer()();
  IntColumn get snoozeUntil => integer().nullable()();
  BoolColumn get remindOnWake => boolean().withDefault(const Constant(true))();
  TextColumn get dueOn => text().nullable()();

  /// JSON: frequency, interval, days, repeat-from.
  TextColumn get recurrence => text().nullable()();
  IntColumn get leadDays => integer().nullable()();
  TextColumn get groupId => text().nullable()();
  IntColumn get completedAt => integer().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// The `deleted` event that flagged this row, so Undo restores exactly
  /// what that delete removed (E-003).
  TextColumn get deletedByEvent => text().nullable()();

  /// When true, `snooze_until` replaces a recurring item's computed show
  /// time for the current occurrence (E-005).
  BoolColumn get snoozeOverridesShow =>
      boolean().withDefault(const Constant(false))();

  /// When a one-off item's due-date reminder arrives (schema v3, E-019).
  /// Null means On the day, the default; the other choices are set in M7
  /// PR 3. Unused by repeating items, which keep their own reminders.
  TextColumn get dueReminder => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ContextGroupRow')
class ContextGroups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  IntColumn get sortOrder => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One saved Summary position per project, stream or recurring item.
@DataClassName('SummarySlotRow')
class SummarySlots extends Table {
  TextColumn get ownerId => text()();
  TextColumn get groupId => text().nullable()();
  IntColumn get position => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {ownerId};
}

/// The items currently on the Summary and when each surfaced (schema v2,
/// tech plan 4.5). Written in the same transaction as the `surfaced` events,
/// so a crash can never log the same appearance twice. Deleted rows mean
/// "no longer visible"; the row is reinserted when the item returns.
@DataClassName('SummaryVisibleRow')
class SummaryVisible extends Table {
  TextColumn get nodeId => text()();
  IntColumn get surfacedAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {nodeId};
}

/// The activity log (PRD 9). Append-only: rows are never updated.
@DataClassName('EventRow')
@TableIndex(name: 'events_occurred_at', columns: {#occurredAt})
class Events extends Table {
  TextColumn get eventId => text()();
  TextColumn get eventType => text()();
  TextColumn get nodeId => text().nullable()();
  TextColumn get nodeType => text().nullable()();
  TextColumn get domainId => text().nullable()();
  TextColumn get groupId => text().nullable()();
  IntColumn get occurredAt => integer()();
  IntColumn get tzOffsetMinutes => integer()();
  TextColumn get payload => text().withDefault(const Constant('{}'))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {eventId};
}

/// Daily counts of activity log events older than 12 months (schema v3,
/// PRD 9 retention, E-004). Compaction adds to these and removes the raw
/// events in the same transaction. Holds no task content.
@DataClassName('EventDailySummaryRow')
@TableIndex(name: 'event_daily_summaries_day', columns: {#day})
class EventDailySummaries extends Table {
  TextColumn get id => text()();

  /// The logical day in local time, as 'YYYY-MM-DD' (PRD 7, Day starts at).
  TextColumn get day => text()();
  TextColumn get domainId => text().nullable()();
  TextColumn get groupId => text().nullable()();
  TextColumn get eventType => text()();
  IntColumn get count => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CaptureRow')
class Captures extends Table {
  TextColumn get id => text()();
  TextColumn get body => text().named('text')();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Each Smart capture suggestion and what the user did with it (schema v4,
/// M9, E-023). The input text stays on the phone like a capture's; the
/// activity log never gets it. Learning reads the rows whose outcome
/// teaches; "Forget what Sahai learned" soft-deletes them all.
@DataClassName('CorrectionRow')
@TableIndex(name: 'corrections_capture', columns: {#captureId})
class Corrections extends Table {
  TextColumn get id => text()();
  TextColumn get captureId => text().nullable()();
  TextColumn get inputText => text()();

  /// JSON lists of `{type, id?, title}`, domain first (PathStep).
  TextColumn get suggestedPath => text()();
  TextColumn get finalPath => text()();

  /// JSON list of the fields the user changed (ChangedField).
  TextColumn get changedFields => text().withDefault(const Constant('[]'))();

  /// CorrectionOutcome.dbName.
  TextColumn get outcome => text()();

  /// JSON list of the nodes this suggestion created, topmost first, which
  /// Undo deletes.
  TextColumn get createdNodeIds => text().withDefault(const Constant('[]'))();

  /// Whether filing this item finished its capture and took it off the
  /// list, so Undo brings the capture back.
  BoolColumn get closedCapture =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Keyword and alias rules for Smart capture (schema v4, M9 layer 1).
/// They point at a node by id, so a rename or move keeps them working.
@DataClassName('CaptureRuleRow')
class CaptureRules extends Table {
  TextColumn get id => text()();

  /// RuleKind.dbName.
  TextColumn get kind => text()();

  /// Normalised words.
  TextColumn get pattern => text()();
  TextColumn get nodeId => text()();

  /// RuleSource.dbName.
  TextColumn get source => text()();

  /// The correction that taught a learned rule, so its Undo removes it.
  TextColumn get correctionId => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Names Sahai knows, usually people, and what they are to the user
/// (schema v5, M10, E-024). Their places are in [ConnectionPlaces].
@DataClassName('ConnectionRow')
class Connections extends Table {
  TextColumn get id => text()();

  /// As the user writes it: "Sameer".
  TextColumn get name => text()();

  /// What they are to the user, if said: "father".
  TextColumn get relation => text().nullable()();

  /// Other names as a JSON list of strings: ["Dad", "Abba"].
  TextColumn get otherNames => text().withDefault(const Constant('[]'))();

  /// RuleSource.dbName: learned, or added or edited by the user.
  TextColumn get source => text()();

  /// The correction that taught a learned connection, so its Undo removes
  /// it.
  TextColumn get correctionId => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// The places a connection belongs to (schema v5, M10). By node id, so a
/// rename or move keeps them.
@DataClassName('ConnectionPlaceRow')
@TableIndex(name: 'connection_places_connection', columns: {#connectionId})
class ConnectionPlaces extends Table {
  TextColumn get id => text()();
  TextColumn get connectionId => text()();
  TextColumn get nodeId => text()();

  /// RuleSource.dbName.
  TextColumn get source => text()();

  /// The correction that taught a learned link, so its Undo removes it.
  TextColumn get correctionId => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Words speech recognition gets wrong and what the user meant (schema v5,
/// M10, E-026): "S I O" → "SEO".
@DataClassName('SpeechFixRow')
class SpeechFixes extends Table {
  TextColumn get id => text()();

  /// Normalised words as recognised.
  TextColumn get heard => text()();

  /// The words as the user wants them, case kept.
  TextColumn get meant => text()();

  /// RuleSource.dbName.
  TextColumn get source => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A single row (id = 1) of user settings. Defaults are the PRD's.
@DataClassName('SettingsRow')
class SettingsTable extends Table {
  @override
  String get tableName => 'settings';

  IntColumn get id => integer()();

  /// "Day starts at", in minutes after midnight (default 4:00 AM, PRD 7).
  IntColumn get dayStartMinutes => integer().withDefault(const Constant(240))();

  /// Custom set-aside presets as JSON; null means the PRD defaults.
  TextColumn get presets => text().nullable()();
  BoolColumn get notificationsEnabled =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get exactReminders =>
      boolean().withDefault(const Constant(false))();

  /// Reminder time for recurring items, in minutes after midnight (9:00 AM).
  IntColumn get reminderMinutes => integer().withDefault(const Constant(540))();
  IntColumn get defaultLeadDays => integer().withDefault(const Constant(3))();
  BoolColumn get onboardingDone =>
      boolean().withDefault(const Constant(false))();

  /// Smart capture files on its own in trusted domains (schema v4, E-022).
  BoolColumn get autoFile => boolean().withDefault(const Constant(true))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}
