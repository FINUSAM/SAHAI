import 'dart:math';

import '../node_type.dart';
import '../tree.dart';
import 'learner.dart';
import 'model.dart';
import 'similarity.dart';
import 'text.dart';

/// Scores at or above these count as confident at each stage. Set from the
/// fixture in `test/fixtures/suggest_cases.json` (M9).
abstract final class PlaceThresholds {
  static const domain = 0.08;
  static const container = 0.1;
  static const parentTask = 0.5;
  static const duplicate = 0.85;
  static const sameName = 0.8;
}

/// The name of the stream a lone to-do goes into when its domain has none.
const defaultStreamTitle = 'To do';

/// The domain offered when an empty tree gives no hint at all.
const fallbackDomainTitle = 'Personal';

/// Proposes where [input] goes, in three stages (M9, decision record 0011).
///
/// 1. **Domain:** a keyword rule if one matches; a domain named in the text;
///    the best-scoring domain; a starter domain the words point to (an
///    existing domain with that name or a synonym first); or, with nothing to
///    go on, the most used domain, or a new "Personal" on an empty tree.
/// 2. **Project or stream** inside it: one named in the text; the project an
///    "about X" or "for X" phrase names; the best-scoring one; a new project
///    named by that phrase; or a stream, the domain's best or a new "To do".
/// 3. **Parent:** in a project, a task the input is clearly part of makes it
///    a subtask; otherwise it's a new task.
///
/// Every new name is checked against the user's aliases first, and against
/// what's there, so "Office" isn't made next to "Work".
///
/// With [domain] given, as when the user picks another domain on a card,
/// stages 2 and 3 run inside it and keyword rules are not used.
Suggestion place(String input, SuggestModel model, {PathStep? domain}) {
  final tree = model.tree;
  final title = sentenceCase(input.trim());
  final scores = model.score(input);
  var confidence = 1.0;
  var fromRule = false;

  PathStep? container;
  PathStep? parentTask;

  final ruled = domain == null ? model.keywordTarget(input) : null;
  if (ruled != null) {
    fromRule = true;
    for (final n in [...tree.ancestorsOf(ruled.id).reversed, ruled]) {
      final step = _existing(n);
      switch (n.type) {
        case NodeType.domain:
          domain = step;
        case NodeType.project || NodeType.stream:
          container = step;
        case NodeType.task:
          parentTask = step;
        case NodeType.streamItem || NodeType.subtask:
          break;
      }
    }
  }

  if (domain == null) {
    final (step, sure) = _pickDomain(input, model, scores);
    domain = step;
    confidence = min(confidence, sure);
  }
  if (container == null) {
    final (step, sure) = _pickContainer(input, domain, model, scores);
    container = step;
    confidence = min(confidence, sure);
  }

  DuplicateHint? duplicate;
  final containerId = container.nodeId;
  if (parentTask == null &&
      containerId != null &&
      container.type == NodeType.project) {
    final tasks = [
      for (final t in tree.childrenOf(containerId))
        if (t.type == NodeType.task && t.isTodo) t,
    ];
    final same = _closest(title, tasks);
    if (same != null && same.$2 >= PlaceThresholds.duplicate) {
      duplicate = DuplicateHint(nodeId: same.$1.id, title: same.$1.title);
    } else {
      TreeNode? best;
      for (final t in tasks) {
        if ((scores[t.id] ?? 0) >= PlaceThresholds.parentTask &&
            (best == null || scores[t.id]! > scores[best.id]!)) {
          best = t;
        }
      }
      if (best != null) parentTask = _existing(best);
    }
  }

  final itemType = parentTask != null
      ? NodeType.subtask
      : container.type == NodeType.project
      ? NodeType.task
      : NodeType.streamItem;
  final parentId = (parentTask ?? container).nodeId;
  if (duplicate == null && parentId != null) {
    final siblings = [
      for (final s in tree.childrenOf(parentId))
        if (s.type == itemType && s.isTodo) s,
    ];
    final same = _closest(title, siblings);
    if (same != null && same.$2 >= PlaceThresholds.duplicate) {
      duplicate = DuplicateHint(nodeId: same.$1.id, title: same.$1.title);
    }
  }

  final path = [domain, container, ?parentTask];
  final used = {for (final p in path) ?p.nodeId};
  return Suggestion(
    input: input,
    title: title,
    itemType: itemType,
    path: path,
    confidence: fromRule ? max(confidence, 0.9) : confidence,
    duplicate: duplicate,
    fromRule: fromRule,
    connectionNames: [
      for (final c in model.connectionsIn(input))
        if (c.liveNodeIds(tree).any(used.contains)) c.name,
    ],
  );
}

(PathStep, double) _pickDomain(
  String input,
  SuggestModel model,
  Map<String, double> scores,
) {
  final tree = model.tree;
  final domains = tree.roots;
  for (final d in domains) {
    if (containsPhrase(input, d.title)) return (_existing(d), 0.9);
  }

  TreeNode? best;
  var bestScore = 0.0;
  for (final d in domains) {
    var score = scores[d.id] ?? 0;
    for (final n in tree.descendantsOf(d.id)) {
      score = max(score, scores[n.id] ?? 0);
    }
    if (score > bestScore) {
      best = d;
      bestScore = score;
    }
  }
  if (best != null && bestScore >= PlaceThresholds.domain) {
    return (_existing(best), min(1, bestScore * 2));
  }

  final words = features(input);
  StarterDomain? hint;
  var hintHits = 0;
  for (final s in starterDomains) {
    final hits = s.hits(words);
    if (hits > hintHits) {
      hint = s;
      hintHits = hits;
    }
  }
  if (hint != null) {
    for (final d in domains) {
      if (hint.namedBy(d.title)) return (_existing(d), 0.5);
    }
    return (_newStep(model, NodeType.domain, hint.name, null), 0.5);
  }

  if (domains.isNotEmpty) {
    final use = model.domainUse();
    final mostUsed = domains.reduce(
      (a, b) => (use[b.id] ?? 0) > (use[a.id] ?? 0) ? b : a,
    );
    return (_existing(mostUsed), 0.1);
  }
  return (_newStep(model, NodeType.domain, fallbackDomainTitle, null), 0.2);
}

(PathStep, double) _pickContainer(
  String input,
  PathStep domain,
  SuggestModel model,
  Map<String, double> scores,
) {
  final tree = model.tree;
  final domainId = domain.nodeId;
  final candidates = domainId == null
      ? const <TreeNode>[]
      : [
          for (final c in tree.childrenOf(domainId))
            if (SuggestModel.isCandidate(c)) c,
        ];

  for (final c in candidates) {
    if (containsPhrase(input, c.title)) return (_existing(c), 0.9);
  }

  final phrase = projectPhrase(input);
  if (phrase != null) {
    final aliased = domainId == null
        ? null
        : model.aliasFor(phrase, NodeType.project, parentId: domainId);
    if (aliased != null) {
      return (_existing(aliased), 0.8);
    }
    final projects = [
      for (final c in candidates)
        if (c.type == NodeType.project) c,
    ];
    final same = _closest(phrase, projects);
    if (same != null && same.$2 >= PlaceThresholds.sameName) {
      return (_existing(same.$1), 0.8);
    }
  }

  TreeNode? best;
  var bestScore = 0.0;
  for (final c in candidates) {
    final score = scores[c.id] ?? 0;
    if (score > bestScore) {
      best = c;
      bestScore = score;
    }
  }
  if (best != null && bestScore >= PlaceThresholds.container) {
    return (_existing(best), min(1, bestScore * 2));
  }

  if (phrase != null) {
    return (_newStep(model, NodeType.project, phrase, domainId), 0.4);
  }

  final streams = [
    for (final c in candidates)
      if (c.type == NodeType.stream) c,
  ];
  if (streams.isNotEmpty) {
    final stream = streams.reduce(
      (a, b) => (scores[b.id] ?? 0) > (scores[a.id] ?? 0) ? b : a,
    );
    return (_existing(stream), max(0.3, scores[stream.id] ?? 0));
  }
  return (_newStep(model, NodeType.stream, defaultStreamTitle, domainId), 0.3);
}

/// A new step named [title] under [parentId], unless the user's alias for
/// that name points at an existing node of the same type in the same place.
/// Under a new domain nothing can be aliased yet.
PathStep _newStep(
  SuggestModel model,
  NodeType type,
  String title,
  String? parentId,
) {
  final aliased = type != NodeType.domain && parentId == null
      ? null
      : model.aliasFor(title, type, parentId: parentId);
  if (aliased != null) return _existing(aliased);
  return PathStep(type: type, title: title);
}

PathStep _existing(TreeNode n) =>
    PathStep(type: n.type, nodeId: n.id, title: n.title);

(TreeNode, double)? _closest(String title, Iterable<TreeNode> nodes) {
  (TreeNode, double)? best;
  for (final n in nodes) {
    final score = fuzzyTitleMatch(title, n.title);
    if (best == null || score > best.$2) best = (n, score);
  }
  return best;
}

/// Words that end a project phrase, or rule one out when they come first.
// dart format off
const _phraseStops = {
  ...stopWords,
  'january', 'february', 'march', 'april', 'may', 'june', 'july', 'august',
  'september', 'october', 'november', 'december', 'day', 'days', 'hour',
  'hours', 'minute', 'minutes', 'year', 'years', 'now', 'one',
};
// dart format on

/// The name of a project the text points to: the words after "about",
/// "for", "on", "re" or "regarding" ("…about the website launch" → "Website
/// launch"), or a run of capitalised words that doesn't start the sentence
/// ("…the Acme Rebrand deck"). A single lower-case word after "for" ("for
/// mum") is too weak to name a project, so it's left out. Null when
/// nothing fits.
String? projectPhrase(String input) {
  final after = RegExp(
    r'\b(?:about|for|on|re|regarding)\s+(?:(?:the|a|an|my|our|his|her|their)\s+)?'
    r"((?:[A-Za-z0-9][A-Za-z0-9'\-]*\s*){1,4})",
    caseSensitive: false,
  ).firstMatch(input);
  if (after != null) {
    final words = <String>[];
    for (final w in after.group(1)!.trim().split(RegExp(r'\s+'))) {
      if (_phraseStops.contains(normalize(w)) ||
          taskVerbs.contains(normalize(w))) {
        break;
      }
      words.add(w);
    }
    final capitalised =
        words.length == 1 && RegExp('^[A-Z]').hasMatch(words.single);
    if (words.length >= 2 || capitalised) {
      return sentenceCase(words.join(' '));
    }
  }
  final caps = RegExp(r'(?<=\S\s+)([A-Z][A-Za-z0-9]+(?:\s+[A-Z][A-Za-z0-9]+)+)')
      .firstMatch(input);
  if (caps != null) return caps.group(1);
  return null;
}
