import 'dart:io';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../shared/time.dart';
import 'database.steps.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Nodes,
    ContextGroups,
    SummarySlots,
    Events,
    Captures,
    SettingsTable,
    SummaryVisible,
    EventDailySummaries,
    Corrections,
    CaptureRules,
    Connections,
    ConnectionPlaces,
    SpeechFixes,
  ],
)
class SahaiDatabase extends _$SahaiDatabase {
  SahaiDatabase(super.executor, {this._clock = const Clock()});

  final Clock _clock;

  /// How many pre-migration copies to keep (tech plan section 5).
  static const keptBackups = 2;

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      final now = utcMillis(_clock);
      await into(settingsTable).insert(
        SettingsTableCompanion.insert(
          id: const Value(1),
          createdAt: now,
          updatedAt: now,
        ),
      );
    },
    // Every upgrade copies the database first and only adds tables and
    // columns; nothing is ever dropped (PRD 13, AT-012).
    // Each step builds the tables as they were at that version (from the
    // generated `database.steps.dart`), so a later change to a table can't
    // alter an older migration. `dart run drift_dev make-migrations` adds
    // the next step and its test.
    onUpgrade: (m, from, to) async {
      await backupBeforeMigration(from);
      await stepByStep(
        // v2 (M2): the Summary's current card set, for surfaced events.
        from1To2: (m, schema) => m.createTable(schema.summaryVisible),
        // v3 (M7): daily totals for the compacted log (E-004), and when a
        // one-off item's due-date reminder arrives (E-019).
        from2To3: (m, schema) async {
          await m.createTable(schema.eventDailySummaries);
          await m.createIndex(schema.eventDailySummariesDay);
          await m.addColumn(schema.nodes, schema.nodes.dueReminder);
        },
        // v4 (M9): Smart capture's corrections and rules, and the auto-file
        // switch (E-022, E-023).
        from3To4: (m, schema) async {
          await m.createTable(schema.corrections);
          await m.createIndex(schema.correctionsCapture);
          await m.createTable(schema.captureRules);
          await m.addColumn(schema.settings, schema.settings.autoFile);
        },
        // v5 (M10): connections, their places, and speech fixes (E-024 to
        // E-026).
        from4To5: (m, schema) async {
          await m.createTable(schema.connections);
          await m.createTable(schema.connectionPlaces);
          await m.createIndex(schema.connectionPlacesConnection);
          await m.createTable(schema.speechFixes);
        },
      )(m, from, to);
    },
    beforeOpen: (details) async {
      // WAL lets reads continue during writes. The app checkpoints when it
      // goes to the background so Auto Backup copies a complete file.
      await customSelect('PRAGMA journal_mode = WAL').get();
    },
  );

  /// Copies the database to `pre-migration/sahai-v{from}-{millis}.sqlite`
  /// next to the database file, keeping the newest [keptBackups] copies
  /// (PRD 13, AT-012). Does nothing for an in-memory database.
  Future<void> backupBeforeMigration(int from) async {
    final mainFile = await _mainDatabaseFile();
    if (mainFile == null) return;
    final dir = Directory(
      '${File(mainFile).parent.path}${Platform.pathSeparator}pre-migration',
    );
    await dir.create(recursive: true);
    final target =
        '${dir.path}${Platform.pathSeparator}'
        'sahai-v$from-${utcMillis(_clock)}.sqlite';
    // VACUUM INTO writes a consistent copy even while the database is open.
    await customStatement('VACUUM INTO ?', [target]);
    await _pruneBackups(dir);
  }

  /// The size of the database file and its write-ahead log in bytes: the
  /// files Auto Backup copies (PRD 3, 8.6). The `-shm` file isn't backed up
  /// and isn't counted. 0 for an in-memory database.
  Future<int> fileSizeBytes() async {
    final mainFile = await _mainDatabaseFile();
    if (mainFile == null) return 0;
    var total = 0;
    for (final path in [mainFile, '$mainFile-wal']) {
      final file = File(path);
      if (await file.exists()) total += await file.length();
    }
    return total;
  }

  /// Folds the write-ahead log back into the main file.
  Future<void> checkpoint() =>
      customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();

  Future<String?> _mainDatabaseFile() async {
    final rows = await customSelect('PRAGMA database_list').get();
    for (final row in rows) {
      if (row.read<String>('name') == 'main') {
        final file = row.read<String>('file');
        return file.isEmpty ? null : file;
      }
    }
    return null;
  }

  Future<void> _pruneBackups(Directory dir) async {
    final copies = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.sqlite'))
        .cast<File>()
        .toList();
    // Newest first, by the timestamp after the last '-' in the file name.
    int stamp(File f) {
      final name = f.uri.pathSegments.last.replaceAll('.sqlite', '');
      return int.tryParse(name.substring(name.lastIndexOf('-') + 1)) ?? 0;
    }

    copies.sort((a, b) => stamp(b).compareTo(stamp(a)));
    for (final old in copies.skip(keptBackups)) {
      await old.delete();
    }
  }
}
