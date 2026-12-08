import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../data/database.dart';
import '../data/settings.dart';
import '../engine/node_type.dart';
import '../engine/suggest/connections.dart';
import '../engine/suggest/learner.dart';
import '../engine/tree.dart';
import '../engine/suggest/model.dart';
import '../engine/suggest/placer.dart';
import '../engine/suggest/splitter.dart';
import '../engine/suggest/text.dart';
import '../engine/suggest/trust.dart';
import '../shared/ids.dart';
import '../shared/time.dart';
import 'capture_actions.dart';
import 'connection_actions.dart';
import 'node_actions.dart';

/// Activity log events for Smart capture (M9, E-023). Their node is the
/// item made (or the capture, when nothing was made), and the payload holds
/// ids and changed field names only, never text.
abstract final class SuggestEvents {
  static const accepted = 'suggestion_accepted';
  static const edited = 'suggestion_edited';
  static const autoFiled = 'auto_filed';
  static const dismissed = 'suggestion_dismissed';
  static const undone = 'suggestion_undone';

  static const correctionIdKey = 'correction_id';
  static const changedKey = 'changed_fields';
}

/// One item filed with no question asked, for the snackbar's Undo.
class AutoFiled {
  const AutoFiled({required this.correctionId, required this.label});

  final String correctionId;

  /// "Work › Website launch".
  final String label;
}

/// A join or split the user made on a card, for the snackbar's Undo
/// (E-028): the rule, and how it was before when it already existed.
class SplitLesson {
  const SplitLesson({required this.ruleId, this.before});

  final String ruleId;

  /// The rule as it was, or null when this made it.
  final ({bool enabled, int updatedAt, String source})? before;
}

/// The only code that writes Smart capture's corrections and rules (M9,
/// decision record 0011). Every method is one transaction: the nodes made,
/// the correction, any rule learned and the log events land together or not
/// at all (PRD 13).
class SuggestActions {
  SuggestActions(
    this._db,
    this._nodes, {
    this._clock = const Clock(),
    this._newId = newUuid,
  });

  final SahaiDatabase _db;
  final NodeActions _nodes;
  final Clock _clock;
  final IdGenerator _newId;

  /// The model, built from the tree, the corrections that teach, the
  /// rules (M9 layer 2) and the connections (M10).
  Future<SuggestModel> loadModel() async => SuggestModel.build(
    await _nodes.loadTree(),
    await corrections(),
    await rules(),
    connections: await loadConnections(_db),
  );

  /// [loadModel] again after every change to the tree, corrections or rules.
  Stream<SuggestModel> watchModel() => _db
      .customSelect(
        // drift shares one stream between queries with the same SQL, whatever
        // tables they read, so each watcher here has its own.
        'SELECT 1 AS suggest_model',
        readsFrom: {
          _db.nodes,
          _db.contextGroups,
          _db.corrections,
          _db.captureRules,
          _db.connections,
          _db.connectionPlaces,
        },
      )
      .watch()
      .asyncMap((_) => loadModel());

  /// The live corrections, newest first.
  Future<List<Correction>> corrections() async => [
    for (final row
        in await (_db.select(_db.corrections)
              ..where((c) => c.isDeleted.equals(false))
              ..orderBy([(c) => OrderingTerm.desc(c.createdAt)]))
            .get())
      _toCorrection(row),
  ];

  /// The live rules, learned and manual, newest first.
  Future<List<CaptureRule>> rules() async => [
    for (final row
        in await (_db.select(_db.captureRules)
              ..where((r) => r.isDeleted.equals(false))
              ..orderBy([(r) => OrderingTerm.desc(r.createdAt)]))
            .get())
      _toRule(row),
  ];

  Stream<List<CaptureRule>> watchRules() => _db
      .customSelect('SELECT 1 AS capture_rules', readsFrom: {_db.captureRules})
      .watch()
      .asyncMap((_) => rules());

  /// Trust per domain (M9), again after every new correction.
  Stream<Map<String, TrustStat>> watchTrust() => _db
      .customSelect('SELECT 1 AS trust', readsFrom: {_db.corrections})
      .watch()
      .asyncMap((_) async => domainTrust(await corrections()));

  /// For each capture, the normalised inputs already filed, dismissed or
  /// skipped, so their cards don't come back. Undone ones aren't included:
  /// Undo puts the card back.
  Stream<Map<String, Set<String>>> watchHandled() => _db
      .customSelect('SELECT 1 AS handled', readsFrom: {_db.corrections})
      .watch()
      .asyncMap((_) async => _handled());

  Future<Map<String, Set<String>>> _handled() async {
    final handled = <String, Set<String>>{};
    for (final c in await corrections()) {
      final captureId = c.captureId;
      if (captureId == null || c.outcome == CorrectionOutcome.undone) continue;
      (handled[captureId] ??= {}).add(normalize(c.inputText));
    }
    return handled;
  }

  /// The pieces of [captureText] still waiting for a decision, split with
  /// the user's join and split [rules] (E-028).
  static List<String> pendingInputs(
    String captureText,
    Set<String> handled, {
    List<SplitRule> rules = const [],
  }) => [
    for (final p in pendingPieces(captureText, handled, rules: rules))
      p.piece.text,
  ];

  /// [pendingInputs] as pieces, each with the piece before it when the user
  /// can join the two: the splitter cut them apart, and both still wait.
  static List<({Piece piece, Piece? joinTo})> pendingPieces(
    String captureText,
    Set<String> handled, {
    List<SplitRule> rules = const [],
  }) {
    final all = splitPieces(captureText, rules: rules);
    bool waiting(Piece p) => !handled.contains(normalize(p.text));
    return [
      for (var i = 0; i < all.length; i++)
        if (waiting(all[i]))
          (
            piece: all[i],
            joinTo:
                i > 0 &&
                    all[i].joinable &&
                    waiting(all[i - 1]) &&
                    all[i].lead != null &&
                    all[i - 1].lead != null
                ? all[i - 1]
                : null,
          ),
    ];
  }

  /// The join and split rules that are on, the newest decision first.
  static List<SplitRule> splitRulesOf(Iterable<CaptureRule> rules) {
    final kept = [
      for (final r in rules)
        if (r.enabled && r.kind.splits) r,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return [
      for (final r in kept)
        SplitRule(
          kind: r.kind == RuleKind.join
              ? SplitRuleKind.join
              : SplitRuleKind.split,
          pattern: r.pattern,
        ),
    ];
  }

  Future<List<SplitRule>> _splitRules() async => splitRulesOf(await rules());

  /// "Join with the one above" (E-028): a piece that starts like [piece]
  /// stays with one that starts like [before], in this capture and the
  /// next ones. Learned, so Forget clears it; the result is Undo's token.
  Future<SplitLesson> joinPieces(Piece before, Piece piece) {
    final first = before.lead;
    final second = piece.lead;
    if (first == null || second == null) {
      throw const ActionRejected(RejectReason.emptyTitle);
    }
    return _teachSplit(RuleKind.join, '$first $second');
  }

  /// "Split here" (E-028): [input] becomes two items, the second starting
  /// at word [at] of `displayWords(input)`.
  ///
  /// Where a joint ("and", "also", a comma or a full stop) stands before
  /// that word, Sahai learns to start a new item at the word's lead word
  /// every time; otherwise it learns to cut these exact words there.
  Future<SplitLesson> splitPiece(String input, int at) async {
    final words = displayWords(input);
    if (at < 1 || at >= words.length) {
      throw const ActionRejected(RejectReason.notFound);
    }
    final current = await _splitRules();
    final lead = leadWord(words.sublist(at).join(' '));
    if (lead != null) {
      final general = SplitRule(kind: SplitRuleKind.split, pattern: lead);
      final now = splitPieces(input, rules: current).length;
      final after = splitPieces(input, rules: [general, ...current]);
      // The word rule must make one more cut, and that cut must be here.
      final target = normalize(words.sublist(at).join(' '))
          .replaceFirst(RegExp(r'^(?:and|also|then|plus) '), '');
      if (after.length == now + 1 &&
          after.skip(1).any((p) => target.startsWith(normalize(p.text)))) {
        return _teachSplit(RuleKind.split, lead);
      }
    }
    return _teachSplit(RuleKind.split, exactSplitPattern(input, at));
  }

  /// Undo for [joinPieces] and [splitPiece].
  Future<void> undoSplitLesson(SplitLesson lesson) => _db.transaction(() async {
    final before = lesson.before;
    await (_db.update(
      _db.captureRules,
    )..where((r) => r.id.equals(lesson.ruleId))).write(
      before == null
          ? CaptureRulesCompanion(
              isDeleted: const Value(true),
              updatedAt: Value(utcMillis(_clock)),
            )
          : CaptureRulesCompanion(
              enabled: Value(before.enabled),
              source: Value(before.source),
              updatedAt: Value(before.updatedAt),
            ),
    );
  });

  /// Changes a join or split rule's words in What Sahai has learned. It
  /// becomes the user's own, so Forget keeps it.
  Future<void> editSplitRule(String id, String pattern) async {
    final row = await (_db.select(
      _db.captureRules,
    )..where((r) => r.id.equals(id))).getSingleOrNull();
    if (row == null || row.isDeleted) {
      throw const ActionRejected(RejectReason.notFound);
    }
    final kind = RuleKind.fromDbName(row.kind);
    final words = normalize(pattern).split(' ');
    final ok = switch (kind) {
      RuleKind.join => words.length == 2,
      RuleKind.split => words.length == 1 && words.single.isNotEmpty,
      _ => false,
    };
    if (!ok) throw const ActionRejected(RejectReason.emptyTitle);
    await _updateRule(
      id,
      CaptureRulesCompanion(
        pattern: Value(words.join(' ')),
        source: Value(RuleSource.manual.dbName),
        enabled: const Value(true),
      ),
    );
  }

  Future<SplitLesson> _teachSplit(RuleKind kind, String pattern) =>
      _db.transaction(() async {
        final now = utcMillis(_clock);
        final existing =
            await (_db.select(_db.captureRules)..where(
                  (r) =>
                      r.isDeleted.equals(false) &
                      r.kind.equals(kind.dbName) &
                      r.pattern.equals(pattern),
                ))
                .getSingleOrNull();
        if (existing != null) {
          await (_db.update(
            _db.captureRules,
          )..where((r) => r.id.equals(existing.id))).write(
            CaptureRulesCompanion(
              enabled: const Value(true),
              updatedAt: Value(now),
            ),
          );
          return SplitLesson(
            ruleId: existing.id,
            before: (
              enabled: existing.enabled,
              updatedAt: existing.updatedAt,
              source: existing.source,
            ),
          );
        }
        final id = _newId();
        await _db
            .into(_db.captureRules)
            .insert(
              CaptureRulesCompanion.insert(
                id: id,
                kind: kind.dbName,
                pattern: pattern,
                nodeId: '',
                source: RuleSource.learned.dbName,
                createdAt: now,
                updatedAt: now,
              ),
            );
        return SplitLesson(ruleId: id);
      });

  /// Files [suggested] at [finalPath] with [finalTitle], making any new
  /// levels top-down and then the item, from [captureId] if given (AT-134).
  /// Returns the correction's id, the token for [undo].
  ///
  /// The outcome is accepted when nothing changed and edited otherwise,
  /// unless [outcome] says auto-filed. When the user changed the domain or
  /// project, a distinctive word becomes a keyword rule; renaming a new
  /// place, or picking an existing one instead, becomes an alias (M9).
  Future<String> apply({
    required Suggestion suggested,
    required List<PathStep> finalPath,
    required String finalTitle,
    String? captureId,
    CorrectionOutcome? outcome,
  }) {
    final title = finalTitle.trim();
    if (title.isEmpty) throw const ActionRejected(RejectReason.emptyTitle);
    final itemType = itemTypeFor(finalPath);
    return _db.transaction(() async {
      final model = await loadModel();
      final created = <String>[];
      final resolved = <PathStep>[];
      String? parentId;
      for (final step in finalPath) {
        // A new place with the same name as one already there, such as two
        // cards that both proposed a new "Work", is that place.
        final twin = step.isNew ? _sameNamed(model, step, parentId) : null;
        if (twin != null) {
          resolved.add(
            PathStep(type: step.type, nodeId: twin.id, title: twin.title),
          );
          parentId = twin.id;
        } else if (step.isNew) {
          final id = await _nodes.create(
            type: step.type,
            parentId: parentId,
            title: step.title,
          );
          created.add(id);
          resolved.add(
            PathStep(type: step.type, nodeId: id, title: step.title.trim()),
          );
          parentId = id;
        } else {
          final node = model.tree[step.nodeId!];
          if (node == null || node.type != step.type) {
            throw const ActionRejected(RejectReason.notFound);
          }
          resolved.add(step);
          parentId = node.id;
        }
      }
      final liveCapture = captureId != null && await _isLiveCapture(captureId);
      final itemId = await _nodes.create(
        type: itemType,
        parentId: parentId,
        title: title,
        fromCapture: liveCapture ? captureId : null,
      );
      created.add(itemId);

      final changed = changedFields(suggested, finalPath, title);
      final result =
          outcome ??
          (changed.isEmpty
              ? CorrectionOutcome.accepted
              : CorrectionOutcome.edited);
      final correctionId = _newId();
      final closed =
          liveCapture && await _closeIfDone(captureId, suggested.input);
      await _insertCorrection(
        id: correctionId,
        captureId: captureId,
        input: suggested.input,
        suggested: suggested.path,
        finalPath: resolved,
        changed: changed,
        outcome: result,
        created: created,
        closed: closed,
      );
      await _log(
        switch (result) {
          CorrectionOutcome.autoFiled => SuggestEvents.autoFiled,
          CorrectionOutcome.edited => SuggestEvents.edited,
          _ => SuggestEvents.accepted,
        },
        nodeId: itemId,
        nodeType: itemType.dbName,
        domainId: resolved.first.nodeId,
        payload: {
          CaptureActions.captureIdKey: ?captureId,
          SuggestEvents.correctionIdKey: correctionId,
          SuggestEvents.changedKey: changed,
        },
      );
      if (result != CorrectionOutcome.autoFiled) {
        await _learn(
          model,
          suggested,
          finalPath,
          resolved,
          changed,
          correctionId,
        );
      }
      return correctionId;
    });
  }

  /// Marks [suggested] as not wanted ([CorrectionOutcome.dismissed]) or
  /// already there ([CorrectionOutcome.duplicate]): its card goes, and no
  /// item is made (AT-136). Returns the token for [undo].
  Future<String> dismiss({
    required Suggestion suggested,
    String? captureId,
    CorrectionOutcome outcome = CorrectionOutcome.dismissed,
  }) {
    assert(
      outcome == CorrectionOutcome.dismissed ||
          outcome == CorrectionOutcome.duplicate,
    );
    return _db.transaction(() async {
      final correctionId = _newId();
      final closed =
          captureId != null &&
          await _isLiveCapture(captureId) &&
          await _closeIfDone(captureId, suggested.input);
      await _insertCorrection(
        id: correctionId,
        captureId: captureId,
        input: suggested.input,
        suggested: suggested.path,
        finalPath: const [],
        changed: const [],
        outcome: outcome,
        created: const [],
        closed: closed,
      );
      await _log(
        SuggestEvents.dismissed,
        nodeId: captureId,
        nodeType: CaptureActions.eventNodeType,
        payload: {
          SuggestEvents.correctionIdKey: correctionId,
          'outcome': outcome.dbName,
        },
      );
      return correctionId;
    });
  }

  /// Takes back [apply] or [dismiss] (AT-135): the nodes it made are deleted
  /// (soft, as Delete does), its capture comes back if it had finished it,
  /// the rules it taught go, and its card returns. A filed suggestion stays
  /// as `undone`, which counts against trust and teaches nothing.
  Future<void> undo(String correctionId) => _db.transaction(() async {
    final row = await (_db.select(
      _db.corrections,
    )..where((c) => c.id.equals(correctionId))).getSingleOrNull();
    if (row == null || row.isDeleted) {
      throw const ActionRejected(RejectReason.notFound);
    }
    final outcome = CorrectionOutcome.fromDbName(row.outcome);
    if (outcome == CorrectionOutcome.undone) {
      throw const ActionRejected(RejectReason.staleUndo);
    }
    final created = (jsonDecode(row.createdNodeIds) as List).cast<String>();
    if (created.isNotEmpty) {
      final tree = await _nodes.loadTree();
      if (tree.contains(created.first)) await _nodes.delete(created.first);
      // The capture's "items made" counts `converted` events, so the item
      // Undo takes back must stop counting.
      await (_db.update(_db.events)..where(
            (e) =>
                e.eventType.equals(EventTypes.converted) &
                e.nodeId.isIn(created),
          ))
          .write(
            EventsCompanion(
              isDeleted: const Value(true),
              updatedAt: Value(utcMillis(_clock)),
            ),
          );
    }
    final captureId = row.captureId;
    if (row.closedCapture && captureId != null) {
      await (_db.update(
        _db.captures,
      )..where((c) => c.id.equals(captureId))).write(
        CapturesCompanion(
          isDeleted: const Value(false),
          updatedAt: Value(utcMillis(_clock)),
        ),
      );
    }
    final filed = outcome.teaches;
    await (_db.update(
      _db.corrections,
    )..where((c) => c.id.equals(correctionId))).write(
      CorrectionsCompanion(
        outcome: filed
            ? Value(CorrectionOutcome.undone.dbName)
            : const Value.absent(),
        isDeleted: filed ? const Value.absent() : const Value(true),
        closedCapture: const Value(false),
        updatedAt: Value(utcMillis(_clock)),
      ),
    );
    await (_db.update(
      _db.captureRules,
    )..where((r) => r.correctionId.equals(correctionId))).write(
      CaptureRulesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(utcMillis(_clock)),
      ),
    );
    await (_db.update(
      _db.connections,
    )..where((c) => c.correctionId.equals(correctionId))).write(
      ConnectionsCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(utcMillis(_clock)),
      ),
    );
    await (_db.update(
      _db.connectionPlaces,
    )..where((p) => p.correctionId.equals(correctionId))).write(
      ConnectionPlacesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(utcMillis(_clock)),
      ),
    );
    await _log(
      SuggestEvents.undone,
      nodeId: created.isEmpty ? captureId : created.last,
      nodeType: null,
      payload: {SuggestEvents.correctionIdKey: correctionId},
    );
  });

  /// Files every waiting piece of [captureId] that Sahai is trusted to file
  /// on its own (M9, E-022, AT-137). Pieces that need a new place, look like
  /// a duplicate, or are in a domain without enough trust are left as cards.
  Future<List<AutoFiled>> autoFile(String captureId) async {
    if (!(await readSettings(_db)).autoFile) return const [];
    final row = await (_db.select(
      _db.captures,
    )..where((c) => c.id.equals(captureId))).getSingleOrNull();
    if (row == null || row.isDeleted) return const [];
    final filed = <AutoFiled>[];
    final handled = (await _handled())[captureId] ?? const {};
    for (final input in pendingInputs(
      row.body,
      handled,
      rules: await _splitRules(),
    )) {
      final model = await loadModel();
      final suggestion = place(input, model);
      final trust = domainTrust(await corrections());
      if (!canAutoFile(suggestion, trust, enabled: true)) continue;
      final id = await apply(
        suggested: suggestion,
        finalPath: suggestion.path,
        finalTitle: suggestion.title,
        captureId: captureId,
        outcome: CorrectionOutcome.autoFiled,
      );
      filed.add(AutoFiled(correctionId: id, label: suggestion.label));
    }
    return filed;
  }

  /// A manual keyword rule: text with [pattern] goes to [nodeId] (M9).
  Future<String> addRule(String pattern, String nodeId) {
    final clean = normalize(pattern);
    if (clean.isEmpty) throw const ActionRejected(RejectReason.emptyTitle);
    return _db.transaction(() async {
      final tree = await _nodes.loadTree();
      final node = tree[nodeId];
      if (node == null || !SuggestModel.isCandidate(node)) {
        throw const ActionRejected(RejectReason.notFound);
      }
      return _upsertRule(
        RuleKind.keyword,
        clean,
        nodeId,
        RuleSource.manual,
        null,
      );
    });
  }

  Future<void> setRuleEnabled(String id, {required bool enabled}) =>
      _updateRule(id, CaptureRulesCompanion(enabled: Value(enabled)));

  Future<void> deleteRule(String id) =>
      _updateRule(id, const CaptureRulesCompanion(isDeleted: Value(true)));

  /// Undo for [deleteRule].
  Future<void> restoreRule(String id) => _db.transaction(() async {
    final row = await (_db.select(
      _db.captureRules,
    )..where((r) => r.id.equals(id))).getSingleOrNull();
    if (row == null) throw const ActionRejected(RejectReason.notFound);
    await (_db.update(_db.captureRules)..where((r) => r.id.equals(id))).write(
      CaptureRulesCompanion(
        isDeleted: const Value(false),
        updatedAt: Value(utcMillis(_clock)),
      ),
    );
  });

  /// "Forget what Sahai learned": every correction, learned rule, learned
  /// connection and place link, and learned speech fix goes (soft-deleted,
  /// like the rest of the data). What the user wrote or edited stays (E-023,
  /// E-025).
  Future<void> forgetLearning() => _db.transaction(() async {
    final now = utcMillis(_clock);
    await (_db.update(
      _db.corrections,
    )..where((c) => c.isDeleted.equals(false))).write(
      CorrectionsCompanion(isDeleted: const Value(true), updatedAt: Value(now)),
    );
    await (_db.update(_db.captureRules)..where(
          (r) =>
              r.isDeleted.equals(false) &
              r.source.equals(RuleSource.learned.dbName),
        ))
        .write(
          CaptureRulesCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(now),
          ),
        );
    final learned = RuleSource.learned.dbName;
    await (_db.update(_db.connections)
          ..where((c) => c.isDeleted.equals(false) & c.source.equals(learned)))
        .write(
          ConnectionsCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(now),
          ),
        );
    await (_db.update(_db.connectionPlaces)
          ..where((p) => p.isDeleted.equals(false) & p.source.equals(learned)))
        .write(
          ConnectionPlacesCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(now),
          ),
        );
    await (_db.update(_db.speechFixes)
          ..where((f) => f.isDeleted.equals(false) & f.source.equals(learned)))
        .write(
          SpeechFixesCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(now),
          ),
        );
  });

  /// The item a path makes: a task in a project, a stream item in a stream,
  /// a subtask under a task.
  static NodeType itemTypeFor(List<PathStep> path) {
    if (path.length < 2 || path.first.type != NodeType.domain) {
      throw const ActionRejected(RejectReason.invalidParent);
    }
    return switch (path.last.type) {
      NodeType.project => NodeType.task,
      NodeType.stream => NodeType.streamItem,
      NodeType.task => NodeType.subtask,
      _ => throw const ActionRejected(RejectReason.invalidParent),
    };
  }

  /// The fields that differ between what was suggested and what was chosen.
  static List<String> changedFields(
    Suggestion suggested,
    List<PathStep> finalPath,
    String finalTitle,
  ) {
    PathStep? at(List<PathStep> path, int i) =>
        i < path.length ? path[i] : null;
    bool same(PathStep? a, PathStep? b) =>
        a == null ? b == null : b != null && a.sameAs(b);
    return [
      if (!same(at(suggested.path, 0), at(finalPath, 0))) ChangedField.domain,
      if (!same(at(suggested.path, 1), at(finalPath, 1)))
        ChangedField.container,
      if (!same(at(suggested.path, 2), at(finalPath, 2))) ChangedField.parent,
      if (finalTitle.trim() != suggested.title.trim()) ChangedField.title,
    ];
  }

  Future<void> _learn(
    SuggestModel model,
    Suggestion suggested,
    List<PathStep> finalPath,
    List<PathStep> resolved,
    List<String> changed,
    String correctionId,
  ) async {
    if (changed.contains(ChangedField.domain) ||
        changed.contains(ChangedField.container)) {
      final word = distinctiveWord(suggested.input, model);
      final target = changed.contains(ChangedField.domain)
          ? resolved[0].nodeId!
          : resolved[1].nodeId!;
      if (word != null) {
        await _upsertRule(
          RuleKind.keyword,
          word,
          target,
          RuleSource.learned,
          correctionId,
        );
      }
    }
    for (var i = 0; i < 2 && i < suggested.path.length; i++) {
      final proposed = suggested.path[i];
      final chosen = resolved[i];
      if (!proposed.isNew ||
          proposed.type != chosen.type ||
          finalPath[i].sameAs(proposed) ||
          normalize(proposed.title) == normalize(chosen.title)) {
        continue;
      }
      await _upsertRule(
        RuleKind.alias,
        normalize(proposed.title),
        chosen.nodeId!,
        RuleSource.learned,
        correctionId,
      );
    }
    await _learnConnections(model, suggested.input, resolved, correctionId);
  }

  /// Connections an item teaches when it's filed (M10, E-024): each
  /// connection it names gains the place it went to, unless it's already
  /// linked there or to its domain; each new name becomes a learned
  /// connection linked to that place. A name the user switched off or
  /// deleted is left alone.
  Future<void> _learnConnections(
    SuggestModel model,
    String input,
    List<PathStep> resolved,
    String correctionId,
  ) async {
    final placeId = resolved[1].nodeId!;
    final covered = {for (final p in resolved.take(2)) p.nodeId!};
    final now = utcMillis(_clock);
    final known = await loadConnections(_db);
    final deleted = await (_db.select(
      _db.connections,
    )..where((c) => c.isDeleted.equals(true))).get();
    final takenNames = {
      for (final c in known) ...c.callNames,
      for (final c in deleted) normalize(c.name),
    };

    Future<void> link(String connectionId) => _db
        .into(_db.connectionPlaces)
        .insert(
          ConnectionPlacesCompanion.insert(
            id: _newId(),
            connectionId: connectionId,
            nodeId: placeId,
            source: RuleSource.learned.dbName,
            correctionId: Value(correctionId),
            createdAt: now,
            updatedAt: now,
          ),
        );

    for (final c in known) {
      if (!c.enabled || !c.namedIn(input)) continue;
      if (c.places.any((p) => covered.contains(p.nodeId))) continue;
      await link(c.id);
    }
    final placeTitles = [
      for (final n in model.tree.nodes)
        if (n.type != NodeType.task && SuggestModel.isCandidate(n)) n.title,
      for (final p in resolved) p.title,
    ];
    for (final name in namesIn(input, placeTitles: placeTitles)) {
      if (takenNames.contains(normalize(name))) continue;
      final id = _newId();
      await _db
          .into(_db.connections)
          .insert(
            ConnectionsCompanion.insert(
              id: id,
              name: name,
              source: RuleSource.learned.dbName,
              correctionId: Value(correctionId),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await link(id);
    }
  }

  /// Adds a rule, or points an existing one with the same kind and pattern
  /// at [nodeId] instead, so one word never sends text two ways.
  Future<String> _upsertRule(
    RuleKind kind,
    String pattern,
    String nodeId,
    RuleSource source,
    String? correctionId,
  ) async {
    final now = utcMillis(_clock);
    final existing =
        await (_db.select(_db.captureRules)..where(
              (r) =>
                  r.isDeleted.equals(false) &
                  r.kind.equals(kind.dbName) &
                  r.pattern.equals(pattern),
            ))
            .getSingleOrNull();
    if (existing != null) {
      await (_db.update(
        _db.captureRules,
      )..where((r) => r.id.equals(existing.id))).write(
        CaptureRulesCompanion(
          nodeId: Value(nodeId),
          source: Value(source.dbName),
          correctionId: Value(correctionId),
          enabled: const Value(true),
          updatedAt: Value(now),
        ),
      );
      return existing.id;
    }
    final id = _newId();
    await _db
        .into(_db.captureRules)
        .insert(
          CaptureRulesCompanion.insert(
            id: id,
            kind: kind.dbName,
            pattern: pattern,
            nodeId: nodeId,
            source: source.dbName,
            correctionId: Value(correctionId),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> _updateRule(String id, CaptureRulesCompanion change) =>
      _db.transaction(() async {
        final row = await (_db.select(
          _db.captureRules,
        )..where((r) => r.id.equals(id))).getSingleOrNull();
        if (row == null || row.isDeleted) {
          throw const ActionRejected(RejectReason.notFound);
        }
        await (_db.update(_db.captureRules)..where((r) => r.id.equals(id)))
            .write(change.copyWith(updatedAt: Value(utcMillis(_clock))));
      });

  static TreeNode? _sameNamed(
    SuggestModel model,
    PathStep step,
    String? parentId,
  ) {
    final name = normalize(step.title);
    final siblings = parentId == null
        ? model.tree.roots
        : model.tree.childrenOf(parentId);
    for (final n in siblings) {
      if (n.type == step.type &&
          SuggestModel.isCandidate(n) &&
          normalize(n.title) == name) {
        return n;
      }
    }
    return null;
  }

  /// Takes the capture off the list once every piece of it is handled,
  /// counting [input], which is being handled now. Returns whether it did.
  Future<bool> _closeIfDone(String captureId, String input) async {
    final row = await (_db.select(
      _db.captures,
    )..where((c) => c.id.equals(captureId))).getSingleOrNull();
    if (row == null || row.isDeleted) return false;
    final handled = {...?(await _handled())[captureId], normalize(input)};
    if (pendingInputs(
      row.body,
      handled,
      rules: await _splitRules(),
    ).isNotEmpty) {
      return false;
    }
    await (_db.update(
      _db.captures,
    )..where((c) => c.id.equals(captureId))).write(
      CapturesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(utcMillis(_clock)),
      ),
    );
    return true;
  }

  Future<bool> _isLiveCapture(String id) async {
    final row = await (_db.select(
      _db.captures,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    return row != null && !row.isDeleted;
  }

  Future<void> _insertCorrection({
    required String id,
    required String? captureId,
    required String input,
    required List<PathStep> suggested,
    required List<PathStep> finalPath,
    required List<String> changed,
    required CorrectionOutcome outcome,
    required List<String> created,
    required bool closed,
  }) async {
    final now = utcMillis(_clock);
    await _db
        .into(_db.corrections)
        .insert(
          CorrectionsCompanion.insert(
            id: id,
            captureId: Value(captureId),
            inputText: input,
            suggestedPath: jsonEncode([for (final s in suggested) s.toJson()]),
            finalPath: jsonEncode([for (final s in finalPath) s.toJson()]),
            changedFields: Value(jsonEncode(changed)),
            outcome: outcome.dbName,
            createdNodeIds: Value(jsonEncode(created)),
            closedCapture: Value(closed),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> _log(
    String eventType, {
    required String? nodeId,
    required String? nodeType,
    String? domainId,
    Map<String, Object?> payload = const {},
  }) async {
    final now = utcMillis(_clock);
    await _db
        .into(_db.events)
        .insert(
          EventsCompanion.insert(
            eventId: _newId(),
            eventType: eventType,
            nodeId: Value(nodeId),
            nodeType: Value(nodeType),
            domainId: Value(domainId),
            occurredAt: now,
            tzOffsetMinutes: tzOffsetMinutes(_clock),
            payload: Value(jsonEncode(payload)),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  static List<PathStep> _path(String json) => [
    for (final step in jsonDecode(json) as List)
      PathStep.fromJson((step as Map).cast<String, Object?>()),
  ];

  static Correction _toCorrection(CorrectionRow row) => Correction(
    id: row.id,
    captureId: row.captureId,
    inputText: row.inputText,
    suggestedPath: _path(row.suggestedPath),
    finalPath: _path(row.finalPath),
    changedFields: (jsonDecode(row.changedFields) as List).cast<String>(),
    outcome: CorrectionOutcome.fromDbName(row.outcome),
    at: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
  );

  static CaptureRule _toRule(CaptureRuleRow row) => CaptureRule(
    id: row.id,
    kind: RuleKind.fromDbName(row.kind),
    pattern: row.pattern,
    nodeId: row.nodeId,
    source: RuleSource.fromDbName(row.source),
    enabled: row.enabled,
    updatedAt: row.updatedAt,
  );
}
