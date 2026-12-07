import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/actions/capture_actions.dart';
import 'package:sahai/actions/node_actions.dart';
import 'package:sahai/actions/suggest_actions.dart';
import 'package:sahai/data/settings.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/suggest/placer.dart';
import 'package:sahai/engine/suggest/trust.dart';

import '../helpers.dart';

Matcher rejectedWith(RejectReason reason) =>
    throwsA(isA<ActionRejected>().having((e) => e.reason, 'reason', reason));

/// Smart capture's writes (M9, decision record 0011, E-022, E-023).
void main() {
  late TestApp app;
  late CaptureActions captures;
  late SuggestActions suggest;

  setUp(() {
    app = TestApp();
    var next = 0;
    captures = CaptureActions(
      app.db,
      clock: app.clock.clock,
      newId: () => 'capture-${++next}',
    );
    var n = 0;
    suggest = SuggestActions(
      app.db,
      app.actions,
      clock: app.clock.clock,
      newId: () => 'sug-${++n}',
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

  Future<List<String>> pending(String captureId, String text) async =>
      SuggestActions.pendingInputs(
        text,
        (await suggest.watchHandled().first)[captureId] ?? {},
      );

  Future<bool> captureLive(String id) async =>
      (await captures.watch().first).any((c) => c.id == id);

  test('AT-134 accepting on an empty tree makes the domain, project and task '
      'top-down, from the capture', () async {
    final capture = await captures.add(
      'Email the designer about the website launch',
    );
    final s = await suggestFor('Email the designer about the website launch');
    final correctionId = await acceptAsIs(s, captureId: capture);

    final tree = await app.actions.loadTree();
    final domain = tree.roots.single;
    expect(domain.title, 'Work');
    final project = tree.childrenOf(domain.id).single;
    expect(project.title, 'Website launch');
    expect(project.type, NodeType.project);
    final task = tree.childrenOf(project.id).single;
    expect(task.title, 'Email the designer about the website launch');

    // One piece, now handled: the capture is finished and off the list.
    expect(await captureLive(capture), isFalse);
    final corrections = await suggest.corrections();
    expect(corrections.single.id, correctionId);
    expect(corrections.single.outcome, CorrectionOutcome.accepted);
    expect(corrections.single.finalPath.map((p) => p.nodeId), [
      domain.id,
      project.id,
    ]);

    final events = await app.db.select(app.db.events).get();
    final converted = events.singleWhere(
      (e) => e.eventType == EventTypes.converted,
    );
    expect(converted.nodeId, task.id);
    final accepted = events.singleWhere(
      (e) => e.eventType == SuggestEvents.accepted,
    );
    expect(jsonDecode(accepted.payload), {
      CaptureActions.captureIdKey: capture,
      SuggestEvents.correctionIdKey: correctionId,
      SuggestEvents.changedKey: <String>[],
    });
  });

  test('AT-144 E-023 the activity log never holds the capture text', () async {
    final capture = await captures.add('Send Aslam the rebrand invoice');
    final s = await suggestFor('Send Aslam the rebrand invoice');
    await acceptAsIs(s, captureId: capture);
    for (final e in await app.db.select(app.db.events).get()) {
      expect(e.payload.toLowerCase(), isNot(contains('aslam')));
      expect(e.payload.toLowerCase(), isNot(contains('invoice')));
    }
  });

  test('changing a chip or the title is saved as edited, with what '
      'changed', () async {
    final s = await suggestFor('Pay the credit card bill');
    expect(s.label, 'Money › To do');
    await suggest.apply(
      suggested: s,
      finalPath: [
        const PathStep(type: NodeType.domain, title: 'Finances'),
        s.container,
      ],
      finalTitle: 'Pay HDFC card',
    );
    final c = (await suggest.corrections()).single;
    expect(c.outcome, CorrectionOutcome.edited);
    expect(c.changedFields, [ChangedField.domain, ChangedField.title]);
    final tree = await app.actions.loadTree();
    expect(tree.roots.single.title, 'Finances');
  });

  test('a capture stays listed until every piece is handled', () async {
    const text = 'Book the dentist, pay rent';
    final capture = await captures.add(text);
    expect(await pending(capture, text), ['Book the dentist', 'Pay rent']);

    await acceptAsIs(await suggestFor('Book the dentist'), captureId: capture);
    expect(await captureLive(capture), isTrue);
    expect(await pending(capture, text), ['Pay rent']);

    await acceptAsIs(await suggestFor('Pay rent'), captureId: capture);
    expect(await captureLive(capture), isFalse);
  });

  test('AT-135 Undo deletes what was made, brings the capture and the card '
      'back, and counts against trust', () async {
    const text = 'Email the designer about the website launch';
    final capture = await captures.add(text);
    final s = await suggestFor(text);
    final correctionId = await acceptAsIs(s, captureId: capture);

    await suggest.undo(correctionId);

    expect((await app.actions.loadTree()).nodes, isEmpty);
    expect(await captureLive(capture), isTrue);
    expect(await pending(capture, text), [text]);
    final c = (await suggest.corrections()).single;
    expect(c.outcome, CorrectionOutcome.undone);
    await expectLater(
      suggest.undo(correctionId),
      rejectedWith(RejectReason.staleUndo),
    );
  });

  test('Undo takes the item back out of the capture\'s "items made" '
      'count', () async {
    const text = 'Book the dentist, pay rent';
    final capture = await captures.add(text);
    final correctionId = await acceptAsIs(
      await suggestFor('Book the dentist'),
      captureId: capture,
    );
    Future<int> made() async => (await captures.watch().first)
        .singleWhere((c) => c.id == capture)
        .itemsMade;
    expect(await made(), 1);

    await suggest.undo(correctionId);

    expect(await made(), 0);
  });

  test('Undo of a piece filed into existing places deletes only the '
      'item', () async {
    final domain = await app.actions.create(
      type: NodeType.domain,
      title: 'Work',
    );
    final project = await app.actions.create(
      type: NodeType.project,
      parentId: domain,
      title: 'Website relaunch',
    );
    final s = await suggestFor('Fix the website menu');
    expect(s.container.nodeId, project);
    await suggest.undo(await acceptAsIs(s));
    final tree = await app.actions.loadTree();
    expect(tree.nodes.map((n) => n.id), unorderedEquals([domain, project]));
  });

  test('AT-136 Dismiss and "already there" make nothing and finish the '
      'capture; Undo brings the card back', () async {
    final capture = await captures.add('Buy milk');
    final s = await suggestFor('Buy milk');
    final id = await suggest.dismiss(suggested: s, captureId: capture);
    expect((await app.actions.loadTree()).nodes, isEmpty);
    expect(await captureLive(capture), isFalse);
    expect(
      (await suggest.corrections()).single.outcome,
      CorrectionOutcome.dismissed,
    );

    await suggest.undo(id);
    expect(await captureLive(capture), isTrue);
    expect(await suggest.corrections(), isEmpty);
    expect(await pending(capture, 'Buy milk'), ['Buy milk']);

    await suggest.dismiss(
      suggested: s,
      captureId: capture,
      outcome: CorrectionOutcome.duplicate,
    );
    expect(
      (await suggest.corrections()).single.outcome,
      CorrectionOutcome.duplicate,
    );
  });

  test('AT-139 moving an item teaches a keyword rule for the name in it, and '
      'Undo forgets it', () async {
    final work = await app.actions.create(type: NodeType.domain, title: 'Work');
    await app.actions.create(
      type: NodeType.project,
      parentId: work,
      title: 'Invoices',
    );
    final freelance = await app.actions.create(
      type: NodeType.domain,
      title: 'Freelance',
    );
    final s = await suggestFor('Send Aslam the invoice');
    expect(s.domain.nodeId, work);

    final correction = await suggest.apply(
      suggested: s,
      finalPath: [
        PathStep(type: NodeType.domain, nodeId: freelance, title: 'Freelance'),
        const PathStep(type: NodeType.stream, title: 'Clients'),
      ],
      finalTitle: s.title,
    );
    final rule = (await suggest.rules()).single;
    expect(rule.kind, RuleKind.keyword);
    expect(rule.pattern, 'aslam');
    expect(rule.nodeId, freelance);
    expect(rule.source, RuleSource.learned);

    final next = await suggestFor('Call Aslam about the logo');
    expect(next.fromRule, isTrue);
    expect(next.domain.nodeId, freelance);

    await suggest.undo(correction);
    expect(await suggest.rules(), isEmpty);
  });

  test('renaming a suggested new place teaches an alias', () async {
    final s = await suggestFor('Prepare the quarterly report');
    expect(s.domain.title, 'Work');
    expect(s.domain.isNew, isTrue);
    await suggest.apply(
      suggested: s,
      finalPath: [
        const PathStep(type: NodeType.domain, title: 'Office'),
        s.container,
      ],
      finalTitle: s.title,
    );
    final alias = (await suggest.rules()).single;
    expect(alias.kind, RuleKind.alias);
    expect(alias.pattern, 'work');

    final next = await suggestFor('Review the contract');
    expect(next.domain.title, 'Office');
    expect(next.domain.isNew, isFalse);
  });

  test('AT-137 a trusted domain files on its own; a new place or the setting '
      'off keeps asking', () async {
    final work = await app.actions.create(type: NodeType.domain, title: 'Work');
    final site = await app.actions.create(
      type: NodeType.project,
      parentId: work,
      title: 'Website relaunch',
    );
    for (var i = 0; i < TrustStat.minimumCount; i++) {
      await acceptAsIs(await suggestFor('Website task number $i'));
    }

    final capture = await captures.add('Fix the website footer');
    final filed = await suggest.autoFile(capture);
    expect(filed.single.label, 'Work › Website relaunch');
    final tree = await app.actions.loadTree();
    expect(
      tree.childrenOf(site).map((n) => n.title),
      contains('Fix the website footer'),
    );
    expect(await captureLive(capture), isFalse);
    expect(
      (await suggest.corrections()).where(
        (c) => c.outcome == CorrectionOutcome.autoFiled,
      ),
      hasLength(1),
    );

    // Needs a new place: left as a card.
    final other = await captures.add('Book the dentist');
    expect(await suggest.autoFile(other), isEmpty);
    expect(await captureLive(other), isTrue);

    // Setting off.
    await saveSettings(app.db, nowMillis: 0, autoFile: false);
    final third = await captures.add('Fix the website header');
    expect(await suggest.autoFile(third), isEmpty);
  });

  test('Forget removes the corrections and learned rules, and keeps the '
      'ones the user wrote', () async {
    final d = await app.actions.create(type: NodeType.domain, title: 'Work');
    final s = await suggestFor('Prepare the quarterly report');
    await suggest.apply(
      suggested: s,
      finalPath: [
        PathStep(type: NodeType.domain, nodeId: d, title: 'Work'),
        const PathStep(type: NodeType.stream, title: 'Reports'),
      ],
      finalTitle: s.title,
    );
    await suggest.addRule('Aslam', d);
    // The renamed "To do" taught an alias; Aslam is the user's own.
    expect(await suggest.rules(), hasLength(2));

    await suggest.forgetLearning();
    expect(await suggest.corrections(), isEmpty);
    final rules = await suggest.rules();
    expect(rules.single.source, RuleSource.manual);
    expect(rules.single.pattern, 'aslam');
  });

  test('rules can be switched off and deleted; a rule needs a word and a '
      'place', () async {
    final d = await app.actions.create(type: NodeType.domain, title: 'Work');
    final id = await suggest.addRule('  Acme  ', d);
    await suggest.setRuleEnabled(id, enabled: false);
    expect((await suggest.rules()).single.enabled, isFalse);
    expect((await suggestFor('Call Acme')).fromRule, isFalse);
    await suggest.deleteRule(id);
    expect(await suggest.rules(), isEmpty);

    expect(
      () => suggest.addRule(' ', d),
      rejectedWith(RejectReason.emptyTitle),
    );
    expect(
      () => suggest.addRule('acme', 'missing'),
      rejectedWith(RejectReason.notFound),
    );
  });

  test('PRD 13 a failed accept writes nothing at all', () async {
    final capture = await captures.add('Fix the website menu');
    final s = await suggestFor('Fix the website menu');
    await expectLater(
      suggest.apply(
        suggested: s,
        finalPath: [
          const PathStep(type: NodeType.domain, title: 'Work'),
          const PathStep(
            type: NodeType.project,
            nodeId: 'missing',
            title: 'Gone',
          ),
        ],
        finalTitle: s.title,
        captureId: capture,
      ),
      throwsA(isA<ActionRejected>()),
    );
    expect((await app.actions.loadTree()).nodes, isEmpty);
    expect(await suggest.corrections(), isEmpty);
    expect(await captureLive(capture), isTrue);
    final events = await app.db.select(app.db.events).get();
    expect(events.map((e) => e.eventType), [EventTypes.captured]);
  });

  test('the watched rules, trust and handled pieces update while the tree is '
      'watched too, as on the Capture tab', () async {
    // drift shares one stream between queries with the same SQL, whatever
    // tables each reads. With the tree's "SELECT 1" watched first, these
    // used to wake only when nodes changed.
    final tree = app.actions.watchTree().listen((_) {});
    addTearDown(tree.cancel);
    final rules = <int>[];
    final handled = <int>[];
    final trust = <int>[];
    final subs = [
      suggest.watchRules().listen((r) => rules.add(r.length)),
      suggest.watchHandled().listen((h) => handled.add(h.length)),
      suggest.watchTrust().listen((t) => trust.add(t.length)),
    ];
    addTearDown(() async {
      for (final s in subs) {
        await s.cancel();
      }
    });
    final domain = await app.actions.create(
      type: NodeType.domain,
      title: 'Work',
    );
    await pumpEventQueue();
    await suggest.addRule('Aslam', domain);
    final capture = await captures.add('Fix the website menu');
    await suggest.dismiss(
      suggested: await suggestFor('Fix the website menu'),
      captureId: capture,
    );
    await pumpEventQueue();
    expect(rules.last, 1);
    expect(handled.last, 1);
    final s = await suggestFor('Plan the launch');
    await acceptAsIs(s);
    await pumpEventQueue();
    expect(trust.last, 1);
  });

  test('a new place named like one already there is that place, so two '
      'cards that both proposed a new "Work" make one', () async {
    final first = await suggestFor('Prepare the client presentation');
    final second = await suggestFor('Email the client the slides');
    expect(first.domain.isNew, isTrue);
    expect(second.domain.title, first.domain.title);
    await acceptAsIs(first);
    // The second card still holds the old guess, with "Work" as new.
    await acceptAsIs(second);
    final tree = await app.actions.loadTree();
    expect(tree.roots.map((d) => d.title), [first.domain.title]);
    expect(tree.childrenOf(tree.roots.single.id).map((c) => c.title), [
      first.container.title,
    ]);
  });
}
