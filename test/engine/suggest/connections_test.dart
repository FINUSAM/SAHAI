import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/connections.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/suggest/placer.dart';
import 'package:sahai/engine/tree.dart';

import 'suggest_helpers.dart';

/// Connections steer Smart capture (M10, E-024).
void main() {
  /// Family (To do: Plan the birthday party), Business › Investor
  /// relations (Send the monthly numbers to investors), Work › Admin.
  Tree sample() {
    final t = TitledTree();
    t.add(NodeType.domain, 'family', 'Family');
    t.add(NodeType.stream, 'home', 'To do', parent: 'family');
    t.add(
      NodeType.streamItem,
      'party',
      'Plan the birthday party dinner',
      parent: 'home',
    );
    t.add(NodeType.domain, 'business', 'Business');
    t.add(NodeType.project, 'ir', 'Investor relations', parent: 'business');
    t.add(
      NodeType.task,
      'monthly',
      'Send the monthly numbers to investors',
      parent: 'ir',
    );
    t.add(NodeType.domain, 'work', 'Work');
    t.add(NodeType.stream, 'admin', 'Admin', parent: 'work');
    return t.build();
  }

  Connection sameer({
    List<String> places = const ['family', 'ir'],
    String? relation = 'father',
    bool enabled = true,
  }) => Connection(
    id: 'sameer',
    name: 'Sameer',
    relation: relation,
    places: [
      for (final p in places)
        ConnectionPlace(id: 'l-$p', nodeId: p, source: RuleSource.manual),
    ],
    source: RuleSource.manual,
    enabled: enabled,
  );

  test('AT-145 a person in two places goes where the other words '
      'point', () {
    final model = modelOf(sample(), connections: [sameer()]);

    final money = place('Send Sameer the Q3 numbers', model);
    expect(money.label, 'Business › Investor relations');
    expect(money.connectionNames, ['Sameer']);

    final dinner = place("Sameer's birthday dinner", model);
    expect(dinner.domain.nodeId, 'family');
    expect(dinner.connectionNames, ['Sameer']);
  });

  test('without the connection, the name points nowhere', () {
    final s = place('Ask Sameer about it', modelOf(sample()));
    expect(s.connectionNames, isEmpty);
  });

  test('AT-146 what they are to you finds them too: "dad" is the '
      'father', () {
    final model = modelOf(
      sample(),
      connections: [
        sameer(places: ['family']),
      ],
    );
    final s = place('Call dad about the plumber', model);
    expect(s.domain.nodeId, 'family');
    expect(s.connectionNames, ['Sameer']);
  });

  test('a switched-off connection, or one whose places are all gone, '
      'steers nothing', () {
    expect(
      modelOf(sample(), connections: [sameer(enabled: false)]).connections,
      isEmpty,
    );
    expect(
      modelOf(
        sample(),
        connections: [
          sameer(places: ['deleted']),
        ],
      ).connections,
      isEmpty,
    );
  });

  test('a keyword rule for the name gives way when the connection has two '
      'places', () {
    const rule = CaptureRule(
      id: 'r',
      kind: RuleKind.keyword,
      pattern: 'sameer',
      nodeId: 'ir',
      source: RuleSource.learned,
    );
    final ruled = modelOf(sample(), rules: const [rule]);
    expect(place("Sameer's birthday dinner", ruled).fromRule, isTrue);

    final both = modelOf(
      sample(),
      rules: const [rule],
      connections: [sameer()],
    );
    final s = place("Sameer's birthday dinner", both);
    expect(s.fromRule, isFalse);
    expect(s.domain.nodeId, 'family');
  });

  group('names worth remembering', () {
    test('a capitalised word after the first, possessive or not', () {
      expect(namesIn('Call Sameer about the rent'), ['Sameer']);
      expect(namesIn("Book Sameer's flight"), ['Sameer']);
      expect(namesIn('Sameer needs the deck'), isEmpty);
    });

    test('not a month, a verb, a stop word, an acronym or a place '
        'name', () {
      expect(namesIn('Pay rent in March'), isEmpty);
      expect(namesIn('Write the SEO report'), isEmpty);
      expect(namesIn('Then Call the bank'), isEmpty);
      expect(
        namesIn(
          'Book the Website Relaunch review',
          placeTitles: ['Website relaunch'],
        ),
        isEmpty,
      );
    });
  });

  test('relation words work both ways', () {
    expect(relationForms('father'), containsAll(['dad', 'abba', 'papa']));
    expect(relationForms('Dad'), containsAll(['father', 'abba']));
    expect(relationForms('investor'), {'investor'});
    expect(relationForms('  '), isEmpty);
  });
}
