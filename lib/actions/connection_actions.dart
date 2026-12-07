import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../data/database.dart';
import '../engine/suggest/connections.dart';
import '../engine/suggest/learner.dart';
import '../engine/suggest/model.dart';
import '../shared/ids.dart';
import '../shared/time.dart';
import 'node_actions.dart';

/// The only code that writes connections and their places outside of
/// Smart capture's learning (M10, E-024). Every method is one transaction,
/// and every change can be taken back: delete has [restore], unlink has
/// [restoreLink], and an edit is undone by editing back.
///
/// Anything the user does to a connection makes it theirs ([RuleSource
/// .manual]), so "Forget what Sahai learned" keeps it.
class ConnectionActions {
  ConnectionActions(
    this._db,
    this._nodes, {
    this._clock = const Clock(),
    this._newId = newUuid,
  });

  final SahaiDatabase _db;
  final NodeActions _nodes;
  final Clock _clock;
  final IdGenerator _newId;

  /// The live connections, A to Z, with their live places.
  Future<List<Connection>> load() => loadConnections(_db);

  /// [load] again after every change to connections or their places.
  Stream<List<Connection>> watch() => _db
      .customSelect(
        // Its own SQL: drift shares one stream between identical queries.
        'SELECT 1 AS connections',
        readsFrom: {_db.connections, _db.connectionPlaces},
      )
      .watch()
      .asyncMap((_) => load());

  /// A new connection the user added, with [placeIds] as its places.
  Future<String> add({
    required String name,
    String? relation,
    List<String> otherNames = const [],
    List<String> placeIds = const [],
  }) {
    final clean = name.trim();
    if (clean.isEmpty) throw const ActionRejected(RejectReason.emptyTitle);
    return _db.transaction(() async {
      final id = _newId();
      final now = utcMillis(_clock);
      await _db
          .into(_db.connections)
          .insert(
            ConnectionsCompanion.insert(
              id: id,
              name: clean,
              relation: Value(_blankToNull(relation)),
              otherNames: Value(jsonEncode(_cleanNames(otherNames))),
              source: RuleSource.manual.dbName,
              createdAt: now,
              updatedAt: now,
            ),
          );
      for (final nodeId in placeIds.toSet()) {
        await _insertLink(id, nodeId);
      }
      return id;
    });
  }

  /// Changes the name, what they are to the user, or the other names.
  Future<void> edit(
    String id, {
    required String name,
    String? relation,
    List<String> otherNames = const [],
  }) {
    final clean = name.trim();
    if (clean.isEmpty) throw const ActionRejected(RejectReason.emptyTitle);
    return _update(
      id,
      ConnectionsCompanion(
        name: Value(clean),
        relation: Value(_blankToNull(relation)),
        otherNames: Value(jsonEncode(_cleanNames(otherNames))),
      ),
    );
  }

  Future<void> setEnabled(String id, {required bool enabled}) =>
      _update(id, ConnectionsCompanion(enabled: Value(enabled)));

  /// Deletes the connection (soft, like everything else); [restore] brings
  /// it back with its places.
  Future<void> delete(String id) =>
      _update(id, const ConnectionsCompanion(isDeleted: Value(true)));

  /// Undo for [delete].
  Future<void> restore(String id) => _db.transaction(() async {
    final row = await _row(id);
    if (row == null) throw const ActionRejected(RejectReason.notFound);
    await (_db.update(_db.connections)..where((c) => c.id.equals(id))).write(
      ConnectionsCompanion(
        isDeleted: const Value(false),
        updatedAt: Value(utcMillis(_clock)),
      ),
    );
  });

  /// Links the connection to a domain, project, stream or task. Returns
  /// the link's id, for [unlink]; linking a place twice returns the first.
  Future<String> link(String id, String nodeId) => _db.transaction(() async {
    final row = await _row(id);
    if (row == null || row.isDeleted) {
      throw const ActionRejected(RejectReason.notFound);
    }
    final existing =
        await (_db.select(_db.connectionPlaces)..where(
              (p) =>
                  p.connectionId.equals(id) &
                  p.nodeId.equals(nodeId) &
                  p.isDeleted.equals(false),
            ))
            .getSingleOrNull();
    if (existing != null) return existing.id;
    final linkId = await _insertLink(id, nodeId);
    await _touch(id);
    return linkId;
  });

  /// Takes a place off its connection; [restoreLink] puts it back.
  Future<void> unlink(String linkId) => _setLinkDeleted(linkId, deleted: true);

  /// Undo for [unlink].
  Future<void> restoreLink(String linkId) =>
      _setLinkDeleted(linkId, deleted: false);

  Future<void> _setLinkDeleted(String linkId, {required bool deleted}) =>
      _db.transaction(() async {
        final link = await (_db.select(
          _db.connectionPlaces,
        )..where((p) => p.id.equals(linkId))).getSingleOrNull();
        if (link == null) throw const ActionRejected(RejectReason.notFound);
        await (_db.update(
          _db.connectionPlaces,
        )..where((p) => p.id.equals(linkId))).write(
          ConnectionPlacesCompanion(
            isDeleted: Value(deleted),
            source: Value(RuleSource.manual.dbName),
            updatedAt: Value(utcMillis(_clock)),
          ),
        );
        await _touch(link.connectionId);
      });

  Future<String> _insertLink(String connectionId, String nodeId) async {
    final tree = await _nodes.loadTree();
    final node = tree[nodeId];
    if (node == null || !SuggestModel.isCandidate(node)) {
      throw const ActionRejected(RejectReason.notFound);
    }
    final id = _newId();
    final now = utcMillis(_clock);
    await _db
        .into(_db.connectionPlaces)
        .insert(
          ConnectionPlacesCompanion.insert(
            id: id,
            connectionId: connectionId,
            nodeId: nodeId,
            source: RuleSource.manual.dbName,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  /// Marks the connection as the user's after they changed it.
  Future<void> _touch(String id) =>
      (_db.update(_db.connections)..where((c) => c.id.equals(id))).write(
        ConnectionsCompanion(
          source: Value(RuleSource.manual.dbName),
          updatedAt: Value(utcMillis(_clock)),
        ),
      );

  Future<void> _update(String id, ConnectionsCompanion change) =>
      _db.transaction(() async {
        final row = await _row(id);
        if (row == null || row.isDeleted) {
          throw const ActionRejected(RejectReason.notFound);
        }
        await (_db.update(
          _db.connections,
        )..where((c) => c.id.equals(id))).write(
          change.copyWith(
            source: Value(RuleSource.manual.dbName),
            updatedAt: Value(utcMillis(_clock)),
          ),
        );
      });

  Future<ConnectionRow?> _row(String id) => (_db.select(
    _db.connections,
  )..where((c) => c.id.equals(id))).getSingleOrNull();

  static String? _blankToNull(String? text) {
    final t = text?.trim() ?? '';
    return t.isEmpty ? null : t;
  }

  static List<String> _cleanNames(List<String> names) => [
    for (final n in names)
      if (n.trim().isNotEmpty) n.trim(),
  ];
}

/// The live connections, A to Z, each with its live places, oldest link
/// first. Shared by [ConnectionActions] and Smart capture's model.
Future<List<Connection>> loadConnections(SahaiDatabase db) async {
  final links =
      await (db.select(db.connectionPlaces)
            ..where((p) => p.isDeleted.equals(false))
            ..orderBy([(p) => OrderingTerm.asc(p.createdAt)]))
          .get();
  final byConnection = <String, List<ConnectionPlace>>{};
  for (final l in links) {
    (byConnection[l.connectionId] ??= []).add(
      ConnectionPlace(
        id: l.id,
        nodeId: l.nodeId,
        source: RuleSource.fromDbName(l.source),
      ),
    );
  }
  final rows = await (db.select(
    db.connections,
  )..where((c) => c.isDeleted.equals(false))).get();
  return [
    for (final r in rows)
      Connection(
        id: r.id,
        name: r.name,
        relation: r.relation,
        otherNames: (jsonDecode(r.otherNames) as List).cast<String>(),
        places: byConnection[r.id] ?? const [],
        source: RuleSource.fromDbName(r.source),
        enabled: r.enabled,
      ),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}
