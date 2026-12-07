import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/connections.dart';
import 'package:sahai/engine/suggest/learner.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/tree.dart';

/// Builds a titled tree for the Smart capture tests: ids are given, titles
/// read like real ones.
class TitledTree {
  final List<TreeNode> _nodes = [];
  final Map<String?, int> _order = {};

  String add(
    NodeType type,
    String id,
    String title, {
    String? parent,
    bool done = false,
  }) {
    final order = _order[parent] ?? 0;
    _order[parent] = order + 1;
    _nodes.add(
      TreeNode(
        id: id,
        parentId: parent,
        type: type,
        title: title,
        status: type.hasStatus
            ? (done ? NodeStatus.done : NodeStatus.todo)
            : null,
        sortOrder: order,
      ),
    );
    return id;
  }

  Tree build() => Tree(_nodes);
}

/// A correction that filed [input] at [path] (existing nodes), accepted as
/// suggested, at [at].
Correction filed(
  String input,
  List<PathStep> path, {
  CorrectionOutcome outcome = CorrectionOutcome.accepted,
  DateTime? at,
  String id = 'c',
}) => Correction(
  id: id,
  inputText: input,
  suggestedPath: path,
  finalPath: path,
  changedFields: const [],
  outcome: outcome,
  at: at ?? DateTime.utc(2026, 11, 3),
);

PathStep step(Tree tree, String id) {
  final n = tree[id]!;
  return PathStep(type: n.type, nodeId: n.id, title: n.title);
}

/// The path from the domain down to [id].
List<PathStep> pathTo(Tree tree, String id) => [
  for (final n in [...tree.ancestorsOf(id).reversed, tree[id]!])
    PathStep(type: n.type, nodeId: n.id, title: n.title),
];

SuggestModel modelOf(
  Tree tree, {
  List<Correction> corrections = const [],
  List<CaptureRule> rules = const [],
  List<Connection> connections = const [],
}) => SuggestModel.build(tree, corrections, rules, connections: connections);
