import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../data/database.dart';
import '../engine/speech/speech_fixes.dart';
import '../engine/suggest/model.dart';
import '../engine/suggest/text.dart';
import '../shared/ids.dart';
import '../shared/time.dart';
import 'node_actions.dart';

/// The only code that writes speech fixes (M10, E-026). Every method is one
/// transaction, and every change can be taken back.
class SpeechFixActions {
  SpeechFixActions(
    this._db, {
    this._clock = const Clock(),
    this._newId = newUuid,
  });

  final SahaiDatabase _db;
  final Clock _clock;
  final IdGenerator _newId;

  /// The live fixes, newest first.
  Future<List<SpeechFix>> load() async => [
    for (final r
        in await (_db.select(_db.speechFixes)
              ..where((f) => f.isDeleted.equals(false))
              ..orderBy([(f) => OrderingTerm.desc(f.createdAt)]))
            .get())
      SpeechFix(
        id: r.id,
        heard: r.heard,
        meant: r.meant,
        source: RuleSource.fromDbName(r.source),
        enabled: r.enabled,
      ),
  ];

  /// [load] again after every change.
  Stream<List<SpeechFix>> watch() => _db
      .customSelect('SELECT 1 AS speech_fixes', readsFrom: {_db.speechFixes})
      .watch()
      .asyncMap((_) => load());

  /// A fix the user wrote: [heard] becomes [meant]. One for the same heard
  /// words is changed instead, so they never mean two things.
  Future<String> add(String heard, String meant) =>
      _db.transaction(() => _upsert(heard, meant, RuleSource.manual));

  /// Changes what a fix hears or writes.
  Future<void> edit(String id, {required String heard, required String meant}) {
    final h = normalize(heard);
    final m = meant.trim();
    if (h.isEmpty || m.isEmpty) {
      throw const ActionRejected(RejectReason.emptyTitle);
    }
    return _update(
      id,
      SpeechFixesCompanion(
        heard: Value(h),
        meant: Value(m),
        source: Value(RuleSource.manual.dbName),
      ),
    );
  }

  Future<void> setEnabled(String id, {required bool enabled}) =>
      _update(id, SpeechFixesCompanion(enabled: Value(enabled)));

  /// Deletes a fix (soft); [restore] brings it back.
  Future<void> delete(String id) =>
      _update(id, const SpeechFixesCompanion(isDeleted: Value(true)));

  /// Undo for [delete], and for a fix learned by mistake.
  Future<void> restore(String id) => _db.transaction(() async {
    final row = await _row(id);
    if (row == null) throw const ActionRejected(RejectReason.notFound);
    await (_db.update(_db.speechFixes)..where((f) => f.id.equals(id))).write(
      SpeechFixesCompanion(
        isDeleted: const Value(false),
        updatedAt: Value(utcMillis(_clock)),
      ),
    );
  });

  /// Learns from the user changing [dictated] into [saved] before saving
  /// (see [learnFixes]). Returns the fixes learned, for the snackbar's
  /// Undo, which deletes them with [forgetLearned].
  Future<List<SpeechFix>> learn(String dictated, String saved) {
    final found = learnFixes(dictated, saved);
    if (found.isEmpty) return Future.value(const []);
    return _db.transaction(() async {
      final learned = <SpeechFix>[];
      for (final f in found) {
        final id = await _upsert(f.heard, f.meant, RuleSource.learned);
        learned.add(
          SpeechFix(
            id: id,
            heard: f.heard,
            meant: f.meant,
            source: RuleSource.learned,
          ),
        );
      }
      return learned;
    });
  }

  /// Undo for [learn].
  Future<void> forgetLearned(Iterable<String> ids) => _db.transaction(() async {
    for (final id in ids) {
      await (_db.update(_db.speechFixes)..where((f) => f.id.equals(id))).write(
        SpeechFixesCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(utcMillis(_clock)),
        ),
      );
    }
  });

  Future<String> _upsert(String heard, String meant, RuleSource source) async {
    final h = normalize(heard);
    final m = meant.trim();
    if (h.isEmpty || m.isEmpty) {
      throw const ActionRejected(RejectReason.emptyTitle);
    }
    final now = utcMillis(_clock);
    final existing =
        await (_db.select(_db.speechFixes)
              ..where((f) => f.isDeleted.equals(false) & f.heard.equals(h)))
            .getSingleOrNull();
    if (existing != null) {
      await (_db.update(
        _db.speechFixes,
      )..where((f) => f.id.equals(existing.id))).write(
        SpeechFixesCompanion(
          meant: Value(m),
          source: Value(source.dbName),
          enabled: const Value(true),
          updatedAt: Value(now),
        ),
      );
      return existing.id;
    }
    final id = _newId();
    await _db
        .into(_db.speechFixes)
        .insert(
          SpeechFixesCompanion.insert(
            id: id,
            heard: h,
            meant: m,
            source: source.dbName,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> _update(String id, SpeechFixesCompanion change) =>
      _db.transaction(() async {
        final row = await _row(id);
        if (row == null || row.isDeleted) {
          throw const ActionRejected(RejectReason.notFound);
        }
        await (_db.update(_db.speechFixes)..where((f) => f.id.equals(id)))
            .write(change.copyWith(updatedAt: Value(utcMillis(_clock))));
      });

  Future<SpeechFixRow?> _row(String id) => (_db.select(
    _db.speechFixes,
  )..where((f) => f.id.equals(id))).getSingleOrNull();
}
