// How often Smart capture's first guess is right on real captures (M9,
// decision record 0011).
//
// Usage, from the repo root:
//   dart run tool/suggest_eval.dart private/suggest_eval.csv
//
// The CSV has one capture piece per line and where it really belongs:
//
//   input,place
//   Email Aslam about the quote,Work › Freelance
//   Book the dentist,Health › To do
//   Pick fonts for the site,Work › Website relaunch › Design pages
//
// The place is a domain, then a project or stream, then an optional parent
// task, joined by " › " (or ">"). A project is any level with something
// under it filed as a task. Put the levels that are streams in a line
// starting "#stream," such as "#stream,Health › To do"; every other second
// level is a project. Lines starting "#" are otherwise comments.
//
// It replays the file in order, as the app would be used: Sahai guesses,
// then the right answer is filed as if the user accepted or fixed the card,
// so the next guess knows everything before it. It starts from an empty
// tree, which is how a new user starts.
//
// The file is the owner's real data, so it lives in `private/`, which git
// ignores. Never commit it, and never paste its lines into issues or PRs.
import 'dart:io';

import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/learner.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/suggest/placer.dart';
import 'package:sahai/engine/suggest/text.dart';
import 'package:sahai/engine/suggest/trust.dart';
import 'package:sahai/engine/tree.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('Usage: dart run tool/suggest_eval.dart <file.csv>');
    exitCode = 64;
    return;
  }
  final lines = File(args.first).readAsLinesSync();
  final streams = <String>{};
  final rows = <(String, List<String>)>[];
  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty || line.toLowerCase() == 'input,place') continue;
    if (line.startsWith('#stream,')) {
      streams.add(_key(_levels(line.substring('#stream,'.length))));
      continue;
    }
    if (line.startsWith('#')) continue;
    final comma = line.lastIndexOf(',');
    if (comma <= 0) {
      stderr.writeln('Skipped, no comma: line ${rows.length + 1}');
      continue;
    }
    final levels = _levels(line.substring(comma + 1));
    if (levels.length < 2) {
      stderr.writeln('Skipped, the place needs at least two levels.');
      continue;
    }
    rows.add((_unquote(line.substring(0, comma)), levels));
  }
  if (rows.isEmpty) {
    stderr.writeln('No rows.');
    exitCode = 65;
    return;
  }
  final report = replay(rows, streams);
  stdout.writeln(report);
}

List<String> _levels(String place) => [
  for (final p in place.split(RegExp(r'\s*(?:›|>)\s*')))
    if (p.trim().isNotEmpty) p.trim(),
];

String _key(List<String> levels) => levels.map(normalize).join('/');

String _unquote(String text) {
  final t = text.trim();
  return t.length >= 2 && t.startsWith('"') && t.endsWith('"')
      ? t.substring(1, t.length - 1).replaceAll('""', '"')
      : t;
}

/// Replays [rows] from an empty tree and says how the guesses went.
String replay(List<(String, List<String>)> rows, Set<String> streams) {
  final nodes = <TreeNode>[];
  final corrections = <Correction>[];
  final rules = <String, CaptureRule>{};
  final byPath = <String, TreeNode>{};
  var nextId = 0;
  var sortOrder = 0;
  var domainHits = 0;
  var pathHits = 0;
  var lateHits = 0;
  var lateCount = 0;
  var autoFiled = 0;
  var autoWrong = 0;
  final start = DateTime.utc(2026);

  TreeNode ensure(List<String> levels, int depth) {
    final key = _key(levels.sublist(0, depth + 1));
    final found = byPath[key];
    if (found != null) return found;
    final parent = depth == 0 ? null : ensure(levels, depth - 1);
    final type = switch (depth) {
      0 => NodeType.domain,
      1 => streams.contains(key) ? NodeType.stream : NodeType.project,
      _ => NodeType.task,
    };
    final node = TreeNode(
      id: 'n${nextId++}',
      parentId: parent?.id,
      type: type,
      title: levels[depth],
      status: type.hasStatus ? NodeStatus.todo : null,
      sortOrder: sortOrder++,
    );
    nodes.add(node);
    byPath[key] = node;
    return node;
  }

  for (final (i, (input, levels)) in rows.indexed) {
    final model = SuggestModel.build(
      Tree(nodes),
      corrections,
      rules.values.toList(),
    );
    final guess = place(input, model);
    final got = guess.path.map((p) => normalize(p.title)).toList();
    final want = levels.map(normalize).toList();
    final domainRight = got.first == want.first;
    final pathRight = got.length >= 2 && got[0] == want[0] && got[1] == want[1];
    if (domainRight) domainHits++;
    if (pathRight) pathHits++;
    if (i >= rows.length ~/ 2) {
      lateCount++;
      if (pathRight) lateHits++;
    }
    if (canAutoFile(guess, domainTrust(corrections), enabled: true)) {
      autoFiled++;
      if (!pathRight) autoWrong++;
    }

    // File the right answer, as accepting or fixing the card would.
    final leaf = ensure(levels, levels.length - 1);
    final finalPath = [
      for (final n in [...Tree(nodes).ancestorsOf(leaf.id).reversed, leaf])
        PathStep(type: n.type, nodeId: n.id, title: n.title),
    ];
    final itemType = switch (leaf.type) {
      NodeType.stream => NodeType.streamItem,
      NodeType.task => NodeType.subtask,
      _ => NodeType.task,
    };
    // A fix teaches a keyword rule, as SuggestActions does.
    if (!pathRight) {
      final word = distinctiveWord(input, model);
      if (word != null) {
        rules[word] = CaptureRule(
          id: 'r$i',
          kind: RuleKind.keyword,
          pattern: word,
          nodeId: domainRight ? finalPath[1].nodeId! : finalPath[0].nodeId!,
          source: RuleSource.learned,
        );
      }
    }
    nodes.add(
      TreeNode(
        id: 'n${nextId++}',
        parentId: leaf.id,
        type: itemType,
        title: sentenceCase(input),
        status: NodeStatus.todo,
        sortOrder: sortOrder++,
      ),
    );
    corrections.add(
      Correction(
        id: 'c$i',
        inputText: input,
        suggestedPath: guess.path,
        finalPath: finalPath,
        changedFields: pathRight ? const [] : const ['container'],
        outcome: pathRight
            ? CorrectionOutcome.accepted
            : CorrectionOutcome.edited,
        at: start.add(Duration(minutes: i)),
      ),
    );
  }

  String pct(int hits, int of) =>
      of == 0 ? '-' : '${(hits * 100 / of).toStringAsFixed(0)}%';
  final n = rows.length;
  return [
    '$n pieces, replayed in order from an empty tree',
    'Domain right:                ${pct(domainHits, n)} ($domainHits/$n)',
    'Domain and project/stream:   ${pct(pathHits, n)} ($pathHits/$n)',
    'Same, second half only:      ${pct(lateHits, lateCount)} '
        '($lateHits/$lateCount)',
    'Would have filed on its own: $autoFiled, of which wrong: $autoWrong',
  ].join('\n');
}
