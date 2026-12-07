import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/suggest/trust.dart';

import 'suggest_helpers.dart';

/// Trust per domain and when Sahai files on its own (M9, E-022).
void main() {
  final t = TitledTree()
    ..add(NodeType.domain, 'work', 'Work')
    ..add(NodeType.project, 'site', 'Website relaunch', parent: 'work');
  final tree = t.build();
  final path = pathTo(tree, 'site');

  List<Correction> history(int accepted, int edited) => [
    for (var i = 0; i < accepted; i++)
      filed('a$i', path, id: 'a$i', at: DateTime.utc(2026, 11, 1, 0, i)),
    for (var i = 0; i < edited; i++)
      filed(
        'e$i',
        path,
        id: 'e$i',
        outcome: CorrectionOutcome.edited,
        at: DateTime.utc(2026, 11, 2, 0, i),
      ),
  ];

  Suggestion existing() => Suggestion(
    input: 'Fix the menu',
    title: 'Fix the menu',
    itemType: NodeType.task,
    path: path,
    confidence: 0.6,
  );

  test('AT-137 trust is the share accepted unchanged over the last 20', () {
    final stat = domainTrust(history(18, 2))['work']!;
    expect(stat.count, 20);
    expect(stat.rate, 0.9);
    expect(stat.trusted, isTrue);
    expect(canAutoFile(existing(), {'work': stat}, enabled: true), isTrue);
  });

  test('fewer than 10, or under 90%, keeps asking', () {
    final few = domainTrust(history(9, 0));
    expect(few['work']!.trusted, isFalse);
    final low = domainTrust(history(17, 3));
    expect(low['work']!.trusted, isFalse);
    expect(canAutoFile(existing(), low, enabled: true), isFalse);
  });

  test('only the last 20 count, so trust can be won back', () {
    final old = [
      for (var i = 0; i < 10; i++)
        filed(
          'old$i',
          path,
          id: 'old$i',
          outcome: CorrectionOutcome.edited,
          at: DateTime.utc(2026, 10, 1, 0, i),
        ),
    ];
    expect(domainTrust([...old, ...history(20, 0)])['work']!.rate, 1);
  });

  test('an undone auto-file counts against; dismissed says nothing', () {
    final trust = domainTrust([
      ...history(10, 0),
      filed('u', path, id: 'u', outcome: CorrectionOutcome.undone),
      filed('d', const [], id: 'd', outcome: CorrectionOutcome.dismissed),
    ]);
    expect(trust['work']!.count, 11);
    expect(trust['work']!.unchanged, 10);
  });

  test('never files on its own when a level is new, a duplicate is likely, '
      'or the setting is off', () {
    final trust = domainTrust(history(20, 0));
    final withNew = Suggestion(
      input: 'x',
      title: 'x',
      itemType: NodeType.task,
      path: [
        path.first,
        const PathStep(type: NodeType.project, title: 'New'),
      ],
      confidence: 1,
    );
    expect(canAutoFile(withNew, trust, enabled: true), isFalse);
    final duplicate = Suggestion(
      input: 'x',
      title: 'x',
      itemType: NodeType.task,
      path: path,
      confidence: 1,
      duplicate: const DuplicateHint(nodeId: 'n', title: 'x'),
    );
    expect(canAutoFile(duplicate, trust, enabled: true), isFalse);
    expect(canAutoFile(existing(), trust, enabled: false), isFalse);
  });
}
