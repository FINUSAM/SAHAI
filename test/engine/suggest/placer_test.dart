import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/learner.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/suggest/placer.dart';
import 'package:sahai/engine/tree.dart';

import 'suggest_helpers.dart';

/// Smart capture's three-stage placement (M9, decision record 0011).
void main() {
  /// Work › Website relaunch (Write the copy, Design pages), Work › Admin
  /// stream; Freelance › Clients stream; Health.
  Tree sample() {
    final t = TitledTree();
    t.add(NodeType.domain, 'work', 'Work');
    t.add(NodeType.project, 'site', 'Website relaunch', parent: 'work');
    t.add(NodeType.task, 'copy', 'Write the homepage copy', parent: 'site');
    t.add(NodeType.task, 'design', 'Design the pricing page', parent: 'site');
    t.add(NodeType.stream, 'admin', 'Admin', parent: 'work');
    t.add(NodeType.streamItem, 'expenses', 'Submit expenses', parent: 'admin');
    t.add(NodeType.domain, 'freelance', 'Freelance');
    t.add(NodeType.stream, 'clients', 'Clients', parent: 'freelance');
    t.add(NodeType.domain, 'health', 'Health');
    return t.build();
  }

  group('cold start: an empty tree', () {
    final empty = Tree(const []);

    test('AT-125 Sahai proposes the whole path, marked new', () {
      final s = place(
        'Email the designer about the website launch',
        modelOf(empty),
      );
      expect(s.domain.title, 'Work');
      expect(s.domain.isNew, isTrue);
      expect(s.container.type, NodeType.project);
      expect(s.container.title, 'Website launch');
      expect(s.container.isNew, isTrue);
      expect(s.itemType, NodeType.task);
      expect(s.title, 'Email the designer about the website launch');
      expect(s.allExisting, isFalse);
    });

    test('a lone to-do goes in a new "To do" stream', () {
      final s = place('Pay the credit card bill', modelOf(empty));
      expect(s.label, 'Money › To do');
      expect(s.container.type, NodeType.stream);
      expect(s.itemType, NodeType.streamItem);
    });

    test('with no hint at all, it offers Personal', () {
      final s = place('Xylophone lessons', modelOf(empty));
      expect(s.label, 'Personal › To do');
      expect(s.confidence, lessThan(0.5));
    });
  });

  group('an existing tree', () {
    test('the best-matching project and domain are used', () {
      final s = place('Fix the website menu on mobile', modelOf(sample()));
      expect(s.domain.nodeId, 'work');
      expect(s.container.nodeId, 'site');
      expect(s.itemType, NodeType.task);
      expect(s.allExisting, isTrue);
    });

    test('a domain named in the text wins', () {
      final s = place('Freelance: renew the hosting plan', modelOf(sample()));
      expect(s.domain.nodeId, 'freelance');
      expect(s.container.nodeId, 'clients');
    });

    test('an existing domain with a synonym name is used, not a new one', () {
      final t = TitledTree()..add(NodeType.domain, 'office', 'Office');
      final s = place('Prepare the quarterly report', modelOf(t.build()));
      expect(s.domain.nodeId, 'office');
      expect(s.domain.isNew, isFalse);
    });

    test('an "about X" phrase finds the project already there', () {
      final s = place(
        'Ask Priya about the website relaunch',
        modelOf(sample()),
      );
      expect(s.container.nodeId, 'site');
    });

    test('an item clearly part of an open task becomes its subtask', () {
      final s = place('Write the homepage copy intro', modelOf(sample()));
      expect(s.parentTask?.nodeId, 'copy');
      expect(s.itemType, NodeType.subtask);
    });

    test('a near-identical item is flagged as a likely duplicate', () {
      final s = place('write the homepage copy', modelOf(sample()));
      expect(s.duplicate?.nodeId, 'copy');
      expect(s.parentTask, isNull);
    });

    test('with nothing pointing anywhere, the most used domain is kept', () {
      final tree = sample();
      final model = modelOf(
        tree,
        corrections: [
          filed('Sync with Ravi', pathTo(tree, 'clients'), id: 'c1'),
          filed('Send Ravi the deck', pathTo(tree, 'clients'), id: 'c2'),
        ],
      );
      final s = place('Xylophone lessons', model);
      expect(s.domain.nodeId, 'freelance');
      expect(s.confidence, lessThan(0.5));
    });
  });

  group('learning', () {
    test('AT-129 past corrections teach where similar text goes', () {
      final tree = sample();
      final before = place('Quote for the Kapoor kitchen', modelOf(tree));
      expect(before.container.nodeId, isNot('clients'));

      final model = modelOf(
        tree,
        corrections: [
          filed('Call Kapoor about the kitchen', pathTo(tree, 'clients')),
        ],
      );
      final after = place('Quote for the Kapoor kitchen', model);
      expect(after.domain.nodeId, 'freelance');
      expect(after.container.nodeId, 'clients');
    });

    test('AT-130 a keyword rule sends matching text to its place', () {
      final tree = sample();
      final model = modelOf(
        tree,
        rules: const [
          CaptureRule(
            id: 'r1',
            kind: RuleKind.keyword,
            pattern: 'aslam',
            nodeId: 'freelance',
            source: RuleSource.learned,
          ),
        ],
      );
      final s = place('Send Aslam the website invoice', model);
      expect(s.fromRule, isTrue);
      expect(s.domain.nodeId, 'freelance');
      expect(s.container.nodeId, 'clients');
    });

    test('an alias maps a suggested new name onto an existing place', () {
      final t = TitledTree()..add(NodeType.domain, 'bills', 'Accounts');
      final tree = t.build();
      final plain = place('Pay the electricity bill', modelOf(tree));
      expect(plain.domain.isNew, isTrue);

      final model = modelOf(
        tree,
        rules: const [
          CaptureRule(
            id: 'r1',
            kind: RuleKind.alias,
            pattern: 'money',
            nodeId: 'bills',
            source: RuleSource.learned,
          ),
        ],
      );
      expect(place('Pay the electricity bill', model).domain.nodeId, 'bills');
    });

    test('rules hold after a rename and a move, and stop for a deleted '
        'node', () {
      const rule = CaptureRule(
        id: 'r1',
        kind: RuleKind.keyword,
        pattern: 'aslam',
        nodeId: 'p',
        source: RuleSource.learned,
      );
      final moved = TitledTree()
        ..add(NodeType.domain, 'a', 'Side work')
        ..add(NodeType.domain, 'b', 'Clients')
        ..add(NodeType.project, 'p', 'Aslam rebrand (renamed)', parent: 'b');
      final s = place('Call Aslam', modelOf(moved.build(), rules: [rule]));
      expect(s.domain.nodeId, 'b');
      expect(s.container.nodeId, 'p');

      final deleted = TitledTree()..add(NodeType.domain, 'a', 'Side work');
      final t = place('Call Aslam', modelOf(deleted.build(), rules: [rule]));
      expect(t.fromRule, isFalse);
    });

    test('a switched-off rule is ignored', () {
      final s = place(
        'Send Aslam the website invoice',
        modelOf(
          sample(),
          rules: const [
            CaptureRule(
              id: 'r1',
              kind: RuleKind.keyword,
              pattern: 'aslam',
              nodeId: 'freelance',
              source: RuleSource.manual,
              enabled: false,
            ),
          ],
        ),
      );
      expect(s.fromRule, isFalse);
    });
  });

  group('words', () {
    test('a project phrase comes from "about X" or capitalised words', () {
      expect(
        projectPhrase('email the designer about the website launch'),
        'Website launch',
      );
      expect(projectPhrase('book flights for the Goa trip'), 'Goa trip');
      expect(projectPhrase('send the Acme Rebrand deck'), 'Acme Rebrand');
      expect(projectPhrase('invoice for Acme'), 'Acme');
      expect(projectPhrase('buy a gift for mum'), isNull);
      expect(projectPhrase('book the dentist for Friday'), isNull);
      expect(projectPhrase('call Rahul'), isNull);
    });

    test('a distinctive word is a name, or a word never seen', () {
      final model = modelOf(sample());
      expect(distinctiveWord('Send Aslam the invoice', model), 'aslam');
      expect(distinctiveWord('order more filament', model), 'filament');
      expect(distinctiveWord('Pay the bill', model), isNull);
    });
  });
}
