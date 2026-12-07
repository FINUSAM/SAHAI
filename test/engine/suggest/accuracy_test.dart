import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/placer.dart';
import 'package:sahai/engine/tree.dart';

import 'suggest_helpers.dart';

/// How often Smart capture's first guess is right on a made-up tree (M9).
/// The floors are what the engine reached when this test landed, so a later
/// change can make it better but never quietly worse. Real accuracy is
/// measured on the owner's own captures with `tool/suggest_eval.dart`.
void main() {
  final fixture = jsonDecode(
    File('test/fixtures/suggest_cases.json').readAsStringSync(),
  ) as Map<String, Object?>;

  Tree tree() {
    final t = TitledTree();
    for (final n in (fixture['tree']! as List).cast<Map<String, Object?>>()) {
      t.add(
        NodeType.fromDbName(n['type']! as String),
        n['id']! as String,
        n['title']! as String,
        parent: n['parent'] as String?,
      );
    }
    return t.build();
  }

  test('first guesses on an existing tree: domain and project or stream', () {
    final model = modelOf(tree());
    final cases = (fixture['cases']! as List).cast<Map<String, Object?>>();
    var domainHits = 0;
    var pathHits = 0;
    final misses = <String>[];
    for (final c in cases) {
      final s = place(c['input']! as String, model);
      final expected = c['expect']! as String;
      final label = '${s.domain.title} › ${s.container.title}';
      if (label == expected) {
        pathHits++;
      } else {
        misses.add('${c['input']}: got $label, want $expected');
      }
      if (s.domain.title == expected.split(' › ').first) domainHits++;
    }
    final domainRate = domainHits / cases.length;
    final pathRate = pathHits / cases.length;
    // The report for the PR, and for anyone tuning the thresholds.
    // ignore: avoid_print
    print(
      'Existing tree, ${cases.length} inputs: domain '
      '${(domainRate * 100).toStringAsFixed(0)}%, domain and project or '
      'stream ${(pathRate * 100).toStringAsFixed(0)}%\n'
      '  ${misses.join('\n  ')}',
    );
    expect(domainRate, greaterThanOrEqualTo(_floors.domain));
    expect(pathRate, greaterThanOrEqualTo(_floors.path));
  });

  test('first guesses on an empty tree: the starter domain', () {
    final model = modelOf(Tree(const []));
    final cases = (fixture['coldStart']! as List).cast<Map<String, Object?>>();
    var hits = 0;
    final misses = <String>[];
    for (final c in cases) {
      final s = place(c['input']! as String, model);
      if (s.domain.title == c['domain']) {
        hits++;
      } else {
        misses.add('${c['input']}: got ${s.domain.title}, want ${c['domain']}');
      }
    }
    final rate = hits / cases.length;
    // ignore: avoid_print
    print(
      'Empty tree, ${cases.length} inputs: starter domain '
      '${(rate * 100).toStringAsFixed(0)}%\n  ${misses.join('\n  ')}',
    );
    expect(rate, greaterThanOrEqualTo(_floors.coldStart));
  });
}

/// Reached when M9 landed: 39 of 43, 38 of 43 and 16 of 16.
const _floors = (domain: 0.9, path: 0.88, coldStart: 1.0);
