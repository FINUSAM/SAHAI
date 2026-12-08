import '../node_type.dart';

/// One level of a place in the tree: an existing node, or a new one Sahai
/// would create with [title] (M9). Used for both what Sahai suggested and
/// what the user chose, so the two can be compared field by field.
class PathStep {
  const PathStep({required this.type, required this.title, this.nodeId});

  /// Domain, project, stream or task.
  final NodeType type;

  /// The existing node, or null for one that would be created.
  final String? nodeId;
  final String title;

  bool get isNew => nodeId == null;

  Map<String, Object?> toJson() => {
    'type': type.dbName,
    'id': ?nodeId,
    'title': title,
  };

  static PathStep fromJson(Map<String, Object?> json) => PathStep(
    type: NodeType.fromDbName(json['type']! as String),
    nodeId: json['id'] as String?,
    title: json['title'] as String? ?? '',
  );

  /// The same node, or the same new title at the same type.
  bool sameAs(PathStep other) =>
      type == other.type &&
      (nodeId != null || other.nodeId != null
          ? nodeId == other.nodeId
          : title.trim() == other.title.trim());

  @override
  String toString() => isNew ? '$title (new)' : title;
}

/// An existing item the new one looks like, so the card can offer to skip
/// it instead of making a copy (M9 guardrail).
class DuplicateHint {
  const DuplicateHint({required this.nodeId, required this.title});

  final String nodeId;
  final String title;
}

/// Where Sahai proposes one captured item goes (M9, decision record 0011).
class Suggestion {
  const Suggestion({
    required this.input,
    required this.title,
    required this.itemType,
    required this.path,
    required this.confidence,
    this.duplicate,
    this.fromRule = false,
    this.connectionNames = const [],
  });

  /// The piece of the capture this is for, as split.
  final String input;

  /// The new item's title.
  final String title;

  /// Task, subtask or stream item.
  final NodeType itemType;

  /// Domain first, then the project or stream, then the parent task when
  /// [itemType] is a subtask.
  final List<PathStep> path;

  /// 0 to 1: how sure the weakest level is.
  final double confidence;
  final DuplicateHint? duplicate;

  /// Placed by one of the user's rules.
  final bool fromRule;

  /// The connections named in the input whose places the path uses
  /// (M10), so the card can say why: "Because of Sameer".
  final List<String> connectionNames;

  PathStep get domain => path.first;
  PathStep get container => path[1];

  /// The parent task, for a subtask.
  PathStep? get parentTask => path.length > 2 ? path[2] : null;

  /// Every level already exists, so accepting creates only the item.
  bool get allExisting => path.every((p) => !p.isNew);

  /// "Work › Website launch".
  String get label => path.map((p) => p.title).join(' › ');
}

/// What happened to a suggestion, stored with its correction.
enum CorrectionOutcome {
  /// Accepted as suggested.
  accepted('accepted'),

  /// Accepted after changing a chip or the title.
  edited('edited'),

  /// Not wanted: no item made.
  dismissed('dismissed'),

  /// Skipped because it was already in the tree.
  duplicate('duplicate'),

  /// Filed with no question asked, at high trust.
  autoFiled('auto_filed'),

  /// Undone after being filed. Counts against trust, teaches nothing.
  undone('undone');

  const CorrectionOutcome(this.dbName);

  final String dbName;

  static CorrectionOutcome fromDbName(String value) =>
      values.firstWhere((o) => o.dbName == value);

  /// The final place is one the user agreed with, so it's learned from.
  bool get teaches => this == accepted || this == edited || this == autoFiled;
}

/// The fields a user can change on a card.
abstract final class ChangedField {
  static const domain = 'domain';
  static const container = 'container';
  static const parent = 'parent';
  static const title = 'title';
}

/// One saved suggestion and what the user did with it (M9 plan, E-023).
class Correction {
  const Correction({
    required this.id,
    required this.inputText,
    required this.suggestedPath,
    required this.finalPath,
    required this.changedFields,
    required this.outcome,
    required this.at,
    this.captureId,
  });

  final String id;
  final String? captureId;
  final String inputText;
  final List<PathStep> suggestedPath;

  /// Ids filled in after the item was made; empty when dismissed.
  final List<PathStep> finalPath;
  final List<String> changedFields;
  final CorrectionOutcome outcome;
  final DateTime at;

  /// The domain it ended up in, if it was filed.
  String? get finalDomainId =>
      finalPath.isEmpty ? null : finalPath.first.nodeId;
}

enum RuleKind {
  /// Text containing the pattern goes to the node.
  keyword('keyword'),

  /// A new place with the pattern as its name is the node instead.
  alias('alias'),

  /// Two pieces whose lead words are the pattern stay one item (E-028).
  /// No node: its node id is empty.
  join('join'),

  /// A new item starts at the pattern's word, or at the exact place it
  /// names (E-028). No node: its node id is empty.
  split('split');

  const RuleKind(this.dbName);

  final String dbName;

  static RuleKind fromDbName(String value) =>
      values.firstWhere((k) => k.dbName == value);

  /// Whether the rule shapes how a capture is split rather than where an
  /// item goes.
  bool get splits => this == join || this == split;
}

enum RuleSource {
  learned('learned'),
  manual('manual');

  const RuleSource(this.dbName);

  final String dbName;

  static RuleSource fromDbName(String value) =>
      values.firstWhere((s) => s.dbName == value);
}

/// A keyword or alias rule (M9 layer 1), pointing at a node by id so it
/// still holds after the node is renamed or moved; or a join or split rule
/// for the splitter (E-028), which points at no node.
class CaptureRule {
  const CaptureRule({
    required this.id,
    required this.kind,
    required this.pattern,
    required this.nodeId,
    required this.source,
    this.enabled = true,
    this.updatedAt = 0,
  });

  final String id;
  final RuleKind kind;

  /// Normalised words (see `normalize`).
  final String pattern;
  final String nodeId;
  final RuleSource source;
  final bool enabled;

  /// UTC milliseconds of the last change, so the newest join or split
  /// decides when two disagree.
  final int updatedAt;
}
