import 'dart:math';

import '../node_type.dart';
import '../tree.dart';
import 'connections.dart';
import 'model.dart';
import 'similarity.dart';
import 'text.dart';

/// Each user's own placement model (M9 layer 2, decision record 0011).
///
/// Nothing is trained ahead of time: the model is built from that user's
/// tree and their past corrections every time it's needed, which takes
/// milliseconds for thousands of items. So every accept or fix teaches it at
/// once, and two users' Sahais learn two different sets of habits.
///
/// - Each domain, project, stream and open task has a word profile: its
///   title, the titles under it, and every past input filed there.
/// - A new input is compared with every profile (TF-IDF cosine), and the 5
///   most similar past corrections vote for where they went (the few-shot
///   memory).
class SuggestModel {
  SuggestModel._(
    this.tree,
    this._idf,
    this._profiles,
    this._memory,
    this._rules,
    this.connections,
  );

  factory SuggestModel.build(
    Tree tree,
    List<Correction> corrections,
    List<CaptureRule> rules, {
    List<Connection> connections = const [],
  }) {
    final candidates = [
      for (final n in tree.nodes)
        if (isCandidate(n)) n,
    ];
    final docs = <String, List<String>>{
      for (final n in candidates)
        n.id: [...features(n.title), ...features(n.title)],
    };
    for (final n in candidates) {
      if (n.type == NodeType.task) continue;
      for (final d in tree.descendantsOf(n.id)) {
        docs[n.id]!.addAll(features(d.title));
      }
    }
    final learned = [
      for (final c in corrections)
        if (c.outcome.teaches && c.finalPath.isNotEmpty) c,
    ];
    for (final c in learned) {
      final words = features(c.inputText);
      for (final step in c.finalPath) {
        docs[step.nodeId]?.addAll(words);
      }
    }
    // How rare a word is counts across domains, projects and streams only.
    // Counting every task and past input too would make a word that runs
    // through one project ("website") look common, when it's exactly what
    // tells that project apart.
    final idf = Idf([
      for (final n in candidates)
        if (n.type != NodeType.task) docs[n.id]!,
    ]);
    return SuggestModel._(
      tree,
      idf,
      {for (final e in docs.entries) e.key: idf.vector(e.value)},
      [
        for (final c in learned)
          (vector: idf.vector(features(c.inputText)), correction: c),
      ],
      [
        for (final r in rules)
          if (r.enabled && tree.contains(r.nodeId)) r,
      ],
      [
        for (final c in connections)
          if (c.enabled && c.liveNodeIds(tree).isNotEmpty) c,
      ],
    );
  }

  /// The tree it was built from.
  final Tree tree;
  final Idf _idf;
  final Map<String, Vector> _profiles;
  final List<({Vector vector, Correction correction})> _memory;

  /// The rules that are on and point at a node that still exists.
  final List<CaptureRule> _rules;

  /// The connections that are on and linked to a place that still exists
  /// (M10, E-024).
  final List<Connection> connections;

  /// How much naming a connection adds to each of its places' scores:
  /// enough to make a place confident on its own, while the other words
  /// still choose between two linked places.
  static const connectionBoost = 0.35;

  /// How many past corrections it learned from.
  int get memorySize => _memory.length;

  /// The node types a suggestion can place under, with TODO projects and
  /// tasks only.
  static bool isCandidate(TreeNode n) => switch (n.type) {
    NodeType.domain || NodeType.stream => true,
    NodeType.project || NodeType.task => n.isTodo,
    NodeType.streamItem || NodeType.subtask => false,
  };

  /// Whether any profile or past input has [word] (a feature).
  bool knows(String word) => _idf.knows(word);

  /// The connections [text] names.
  List<Connection> connectionsIn(String text) => mentionedIn(text, connections);

  /// Every candidate's score for [text], 0 to about 1: the cosine with its
  /// profile, plus half the share of the nearest past corrections' votes,
  /// plus [connectionBoost] for the places of each connection it names.
  Map<String, double> score(String text) {
    final scores = _wordScores(text);
    for (final c in connectionsIn(text)) {
      for (final id in c.liveNodeIds(tree)) {
        if (scores.containsKey(id)) {
          scores[id] = min(1, scores[id]! + connectionBoost);
        }
      }
    }
    return scores;
  }

  Map<String, double> _wordScores(String text) {
    final v = _idf.vector(features(text));
    final scores = {
      for (final e in _profiles.entries) e.key: cosine(v, e.value),
    };
    if (v.isEmpty || _memory.isEmpty) return scores;
    final near = [
      for (final m in _memory)
        (sim: cosine(v, m.vector), correction: m.correction),
    ]..sort((a, b) => b.sim.compareTo(a.sim));
    final votes = <String, double>{};
    var total = 0.0;
    for (final m in near.take(5)) {
      if (m.sim < 0.1) break;
      total += m.sim;
      for (final step in m.correction.finalPath) {
        final id = step.nodeId;
        if (id != null) votes[id] = (votes[id] ?? 0) + m.sim;
      }
    }
    if (total == 0) return scores;
    for (final e in votes.entries) {
      if (scores.containsKey(e.key)) {
        scores[e.key] = min(1, scores[e.key]! + 0.5 * e.value / total);
      }
    }
    return scores;
  }

  /// The node a keyword rule sends [text] to, the longest pattern winning.
  /// A rule for the name of a connection with more than one place is left
  /// out: the connection's places compete instead, so one name can belong
  /// to two places.
  TreeNode? keywordTarget(String text) {
    final shared = {
      for (final c in connectionsIn(text))
        if (c.liveNodeIds(tree).length > 1) ...c.callNames,
    };
    CaptureRule? best;
    for (final r in _rules) {
      if (r.kind != RuleKind.keyword ||
          shared.contains(r.pattern) ||
          !containsPhrase(text, r.pattern)) {
        continue;
      }
      if (best == null || r.pattern.length > best.pattern.length) best = r;
    }
    return best == null ? null : tree[best.nodeId];
  }

  /// The node an alias rule says [name] means, if it has [type] and sits
  /// under [parentId] (null for a domain), so a learned name for one
  /// domain's stream never sends text to another domain.
  TreeNode? aliasFor(String name, NodeType type, {String? parentId}) {
    final key = normalize(name);
    for (final r in _rules) {
      if (r.kind == RuleKind.alias && r.pattern == key) {
        final node = tree[r.nodeId];
        if (node != null && node.type == type && node.parentId == parentId) {
          return node;
        }
      }
    }
    return null;
  }

  /// How many past corrections ended in each domain, for a tie-break when
  /// nothing in the text points anywhere.
  Map<String, int> domainUse() {
    final use = <String, int>{};
    for (final m in _memory) {
      final id = m.correction.finalDomainId;
      if (id != null) use[id] = (use[id] ?? 0) + 1;
    }
    return use;
  }
}

/// A word in [input] worth a keyword rule after the user moved it: a name
/// written with a capital that doesn't start the sentence ("Aslam"), or
/// failing that a long word Sahai has never seen. Never a task verb, a stop
/// word or a starter domain's word, which say what, not where. Returned
/// normalised; null when nothing stands out.
String? distinctiveWord(String input, SuggestModel model) {
  final words = input.split(RegExp(r'\s+'));
  bool plain(String w) {
    final n = normalize(w);
    return n.isNotEmpty &&
        !n.contains(' ') &&
        !stopWords.contains(n) &&
        !taskVerbs.contains(n) &&
        !starterDomains.any((s) => s.words.contains(stem(n)));
  }

  for (var i = 1; i < words.length; i++) {
    final w = words[i].replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (w.length >= 3 &&
        w[0] == w[0].toUpperCase() &&
        RegExp('[A-Z]').hasMatch(w[0]) &&
        plain(w)) {
      return normalize(w);
    }
  }
  for (final w in normalize(input).split(' ')) {
    if (w.length >= 5 && plain(w) && !model.knows(stem(w))) return w;
  }
  return null;
}
