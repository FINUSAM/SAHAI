import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/actions/capture_actions.dart';
import 'package:sahai/actions/connection_actions.dart';
import 'package:sahai/actions/node_actions.dart';
import 'package:sahai/actions/speech_fix_actions.dart';
import 'package:sahai/actions/suggest_actions.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/suggest/placer.dart';
import 'package:sahai/shared/ids.dart';

import '../helpers.dart';

Matcher rejectedWith(RejectReason reason) =>
    throwsA(isA<ActionRejected>().having((e) => e.reason, 'reason', reason));

/// Connections and speech fixes: learned, edited, undone, forgotten (M10,
/// E-024 to E-026).
void main() {
  late TestApp app;
  late ConnectionActions connections;
  late SpeechFixActions fixes;
  late SuggestActions suggest;
  late CaptureActions captures;
  late String family;
  late String business;
  late String investors;

  setUp(() async {
    app = TestApp();
    var n = 0;
    IdGenerator ids(String prefix) =>
        () => '$prefix-${++n}';
    connections = ConnectionActions(
      app.db,
      app.actions,
      clock: app.clock.clock,
      newId: ids('conn'),
    );
    fixes = SpeechFixActions(app.db, clock: app.clock.clock, newId: ids('fix'));
    suggest = SuggestActions(
      app.db,
      app.actions,
      clock: app.clock.clock,
      newId: ids('sug'),
    );
    captures = CaptureActions(
      app.db,
      clock: app.clock.clock,
      newId: ids('cap'),
    );
    family = await app.actions.create(type: NodeType.domain, title: 'Family');
    business = await app.actions.create(
      type: NodeType.domain,
      title: 'Business',
    );
    investors = await app.actions.create(
      type: NodeType.project,
      parentId: business,
      title: 'Investor relations',
    );
  });

  tearDown(() => app.close());

  Future<Suggestion> suggestFor(String input) async =>
      place(input, await suggest.loadModel());

  Future<String> acceptAsIs(Suggestion s, {String? captureId}) => suggest.apply(
    suggested: s,
    finalPath: s.path,
    finalTitle: s.title,
    captureId: captureId,
  );

  group('connections the user makes', () {
    test('add, edit, link, unlink and Undo, switch off, delete and '
        'Undo', () async {
      final id = await connections.add(
        name: ' Sameer ',
        relation: 'father',
        otherNames: ['Abba', ' '],
        placeIds: [family],
      );
      var c = (await connections.load()).single;
      expect(c.name, 'Sameer');
      expect(c.relation, 'father');
      expect(c.otherNames, ['Abba']);
      expect(c.places.map((p) => p.nodeId), [family]);
      expect(c.source, RuleSource.manual);

      final link = await connections.link(id, investors);
      expect(await connections.link(id, investors), link);
      expect((await connections.load()).single.places.map((p) => p.nodeId), [
        family,
        investors,
      ]);
      await connections.unlink(link);
      expect((await connections.load()).single.places, hasLength(1));
      await connections.restoreLink(link);
      expect((await connections.load()).single.places, hasLength(2));

      await connections.edit(id, name: 'Sameer S', relation: ' ');
      c = (await connections.load()).single;
      expect(c.name, 'Sameer S');
      expect(c.relation, isNull);
      expect(c.otherNames, isEmpty);

      await connections.setEnabled(id, enabled: false);
      expect((await connections.load()).single.enabled, isFalse);

      await connections.delete(id);
      expect(await connections.load(), isEmpty);
      await connections.restore(id);
      expect((await connections.load()).single.name, 'Sameer S');
    });

    test('a connection needs a name, and a real place', () async {
      expect(() => connections.add(name: '  '), throwsA(isA<ActionRejected>()));
      await expectLater(
        connections.add(name: 'Sameer', placeIds: ['nowhere']),
        rejectedWith(RejectReason.notFound),
      );
      expect(await connections.load(), isEmpty);
    });

    test('AT-145 the connection steers the next suggestion', () async {
      await connections.add(
        name: 'Sameer',
        relation: 'father',
        placeIds: [family, investors],
      );
      final s = await suggestFor('Send Sameer the investor update');
      expect(s.label, 'Business › Investor relations');
      expect(s.connectionNames, ['Sameer']);
      final dad = await suggestFor('Dinner with dad on Friday');
      expect(dad.domain.nodeId, family);
    });
  });

  group('AT-149 connections Sahai learns', () {
    test('filing an item with a name makes a learned connection linked '
        'where it went; Undo takes it back', () async {
      final s = await suggestFor('Send Sameer the investor update');
      expect(s.container.nodeId, investors);
      final correction = await acceptAsIs(s);

      final c = (await connections.load()).single;
      expect(c.name, 'Sameer');
      expect(c.source, RuleSource.learned);
      expect(c.places.single.nodeId, investors);

      await suggest.undo(correction);
      expect(await connections.load(), isEmpty);
    });

    test('the same name filed somewhere new gains that place too', () async {
      await acceptAsIs(await suggestFor('Send Sameer the investor update'));
      final s = await suggest.apply(
        suggested: await suggestFor("Book Sameer's birthday dinner"),
        finalPath: [
          PathStep(type: NodeType.domain, nodeId: family, title: 'Family'),
          const PathStep(type: NodeType.stream, title: 'To do'),
        ],
        finalTitle: "Book Sameer's birthday dinner",
      );
      final c = (await connections.load()).single;
      expect(c.places, hasLength(2));
      expect(c.places.first.nodeId, investors);

      // Already linked there: filing there again adds nothing.
      await acceptAsIs(await suggestFor('Send Sameer the Q3 investor deck'));
      expect((await connections.load()).single.places, hasLength(2));

      await suggest.undo(s);
      expect((await connections.load()).single.places, hasLength(1));
    });

    test('a name the user deleted is not learned again', () async {
      final id = await connections.add(name: 'Sameer');
      await connections.delete(id);
      await acceptAsIs(await suggestFor('Send Sameer the investor update'));
      expect(await connections.load(), isEmpty);
    });

    test('Forget removes learned connections, links and speech fixes, and '
        'keeps what the user made or edited', () async {
      final mine = await connections.add(name: 'Aslam', placeIds: [family]);
      const input = 'Send Aslam and Sameer the investor deck';
      await suggest.apply(
        suggested: await suggestFor(input),
        finalPath: [
          PathStep(type: NodeType.domain, nodeId: business, title: 'Business'),
          PathStep(
            type: NodeType.project,
            nodeId: investors,
            title: 'Investor relations',
          ),
        ],
        finalTitle: input,
      );
      var all = await connections.load();
      expect(all.map((c) => c.name), ['Aslam', 'Sameer']);
      expect(all.first.places, hasLength(2));

      final learned = await fixes.learn(
        'Write the Sio report',
        'Write the SEO report',
      );
      final manual = await fixes.add('pooja', 'Puja');
      expect(learned.single.heard, 'sio');

      await suggest.forgetLearning();
      all = await connections.load();
      expect(all.single.id, mine);
      expect(all.single.places.single.nodeId, family);
      expect((await fixes.load()).single.id, manual);
    });

    test('the activity log never holds a name', () async {
      final capture = await captures.add('Send Sameer the investor update');
      await acceptAsIs(
        await suggestFor('Send Sameer the investor update'),
        captureId: capture,
      );
      await connections.add(name: 'Rukhsana', relation: 'mother');
      for (final e in await app.db.select(app.db.events).get()) {
        expect(e.payload.toLowerCase(), isNot(contains('sameer')));
        expect(e.payload.toLowerCase(), isNot(contains('rukhsana')));
      }
    });
  });

  group('speech fixes', () {
    test('AT-148 learned from an edit, undone, edited, switched off, '
        'deleted and restored', () async {
      final learned = await fixes.learn(
        'Write the Sio report for puja',
        'Write the SEO report for Pooja',
      );
      expect(learned.map((f) => '${f.heard} > ${f.meant}'), [
        'sio > SEO',
        'puja > Pooja',
      ]);
      await fixes.forgetLearned([learned.last.id]);
      expect((await fixes.load()).single.heard, 'sio');

      final id = learned.first.id;
      await fixes.edit(id, heard: 'S I O', meant: 'SEO ');
      var f = (await fixes.load()).single;
      expect(f.heard, 's i o');
      expect(f.meant, 'SEO');
      expect(f.source, RuleSource.manual);

      await fixes.setEnabled(id, enabled: false);
      expect((await fixes.load()).single.enabled, isFalse);
      await fixes.delete(id);
      expect(await fixes.load(), isEmpty);
      await fixes.restore(id);
      f = (await fixes.load()).single;
      expect(f.meant, 'SEO');
    });

    test('one fix per heard words; a fix needs both sides', () async {
      final a = await fixes.add('sio', 'SEO');
      final b = await fixes.add('SIO', 'S.E.O.');
      expect(b, a);
      expect((await fixes.load()).single.meant, 'S.E.O.');
      expect(() => fixes.add(' ', 'x'), throwsA(isA<ActionRejected>()));
      expect(await fixes.learn('Call the bank', 'Email the bank'), isEmpty);
    });
  });
}
