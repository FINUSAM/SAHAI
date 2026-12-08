import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/actions/capture_actions.dart';
import 'package:sahai/actions/suggest_actions.dart';
import 'package:sahai/data/settings.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/suggest/placer.dart';
import 'package:sahai/features/capture/suggestion_cards.dart';
import 'package:sahai/shared/dashed_box.dart';
import 'package:sahai/shared/strings.dart';

import '../helpers.dart';
import '../widget_helpers.dart';

/// Smart capture on screen (M9, decision record 0011): the cards under each
/// capture, their chips and picker, filing on its own with Undo, and What
/// Sahai has learned.
void main() {
  CaptureActions capturesOf(TestApp app) =>
      CaptureActions(app.db, clock: app.clock.clock);
  SuggestActions suggestOf(TestApp app) =>
      SuggestActions(app.db, app.actions, clock: app.clock.clock);

  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(BottomSheet), matching: finder);
  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(AlertDialog), matching: finder);

  /// The chip for [title] at one level, new or not.
  Finder chip(String title, {bool? isNew}) => find.byWidgetPredicate(
    (w) =>
        w is LevelChip &&
        (w.step?.title ?? Strings.noParent) == title &&
        (isNew == null || (w.step?.isNew ?? false) == isNew),
  );

  Future<void> tapText(WidgetTester tester, Finder finder) async {
    // A long list builds lazily: scroll until the row exists, then into view.
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> accept(WidgetTester tester) =>
      tapText(tester, find.widgetWithText(FilledButton, Strings.accept).first);

  /// Ten placements in [domainId] › [projectId] accepted as suggested, so
  /// Sahai is trusted there (AT-137).
  Future<void> trustIn(
    TestApp app,
    String domainId,
    String projectId,
    String domain,
    String project,
  ) async {
    final path = [
      PathStep(type: NodeType.domain, nodeId: domainId, title: domain),
      PathStep(type: NodeType.project, nodeId: projectId, title: project),
    ];
    for (var i = 0; i < 10; i++) {
      // Unlike anything captured below, so none becomes a parent task.
      final input = 'Item $i';
      await suggestOf(app).apply(
        suggested: Suggestion(
          input: input,
          title: input,
          itemType: NodeType.task,
          path: path,
          confidence: 1,
        ),
        finalPath: path,
        finalTitle: input,
      );
      app.clock.advance(const Duration(minutes: 1));
    }
  }

  group('suggestion cards', () {
    testSahai('AT-134 on an empty tree a capture gets a card with the whole '
        'place, new levels dashed, and Accept makes them', (tester) async {
      final app = TestApp();
      await capturesOf(app).add('Book dentist appointment');
      await pumpSahai(tester, app: app, tab: Strings.capture);

      expect(chip('Health', isNew: true), findsOneWidget);
      expect(chip(defaultStreamTitle, isNew: true), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SuggestionCard),
          matching: find.byType(DashedBox),
        ),
        findsNWidgets(2),
      );
      // One piece that says the same as the capture isn't repeated.
      expect(find.text('Book dentist appointment'), findsOneWidget);

      await accept(tester);
      expect(find.text(Strings.filedIn('Health › To do')), findsOneWidget);
      expect(find.text(Strings.nothingCaptured), findsOneWidget);
      final tree = await app.actions.loadTree();
      final item = tree.nodes.singleWhere(
        (n) => n.title == 'Book dentist appointment',
      );
      expect(item.type, NodeType.streamItem);
      expect(tree[item.parentId!]!.title, 'To do');
      expect(tree[tree[item.parentId!]!.parentId!]!.title, 'Health');
    });

    testSahai('AT-135 Undo takes back what Accept made and the card returns', (
      tester,
    ) async {
      final app = TestApp();
      await capturesOf(app).add('Book dentist appointment');
      await pumpSahai(tester, app: app, tab: Strings.capture);
      await accept(tester);

      await tester.tap(find.text(Strings.undo));
      await tester.pumpAndSettle();
      expect((await app.actions.loadTree()).nodes, isEmpty);
      expect(find.text('Book dentist appointment'), findsOneWidget);
      expect(chip('Health', isNew: true), findsOneWidget);
    });

    testSahai('AT-136 Dismiss makes nothing, and "Skip it" on a likely '
        'duplicate makes nothing either', (tester) async {
      final app = TestApp();
      await SampleTree.create(app);
      await capturesOf(app).add('Send invoice');
      app.clock.advance(const Duration(minutes: 1));
      await capturesOf(app).add('Plan the team offsite');
      await pumpSahai(tester, app: app, tab: Strings.capture);
      final before = (await app.actions.loadTree()).nodes.length;

      expect(find.text(Strings.similarTo('Send invoice')), findsOneWidget);
      await tapText(tester, find.text(Strings.skipDuplicate));
      expect(find.text(Strings.skippedDuplicate), findsOneWidget);
      expect(find.text('Send invoice'), findsNothing);

      await tapText(
        tester,
        find.widgetWithText(TextButton, Strings.dismiss).first,
      );
      expect(find.text(Strings.suggestionDismissed), findsOneWidget);
      expect(find.text(Strings.nothingCaptured), findsOneWidget);
      expect((await app.actions.loadTree()).nodes.length, before);

      await tester.tap(find.text(Strings.undo));
      await tester.pumpAndSettle();
      expect(find.text('Plan the team offsite'), findsOneWidget);
      expect(find.byType(SuggestionCard), findsOneWidget);
    });

    testSahai('AT-140 a chip opens a picker: another domain places it again, '
        'a new project can be named, and the change teaches a rule', (
      tester,
    ) async {
      final app = TestApp();
      await SampleTree.create(app);
      final personal = await app.actions.create(
        type: NodeType.domain,
        title: 'Personal',
      );
      await capturesOf(app).add('Pay Kumar for the plumbing');
      await pumpSahai(tester, app: app, tab: Strings.capture);

      await tapText(tester, find.byType(LevelChip).first);
      expect(inSheet(find.text(Strings.chooseLevel('Domain'))), findsOneWidget);
      // Starter domains not made yet are offered too, but Personal only once.
      expect(inSheet(find.text('Health')), findsOneWidget);
      expect(inSheet(find.text('Personal')), findsOneWidget);
      await tapText(tester, inSheet(find.text('Personal')));
      expect(chip('Personal', isNew: false), findsOneWidget);

      await tapText(tester, find.byType(LevelChip).at(1));
      await tapText(
        tester,
        inSheet(find.text(Strings.newLevel(NodeType.project))),
      );
      await tester.enterText(inDialog(find.byType(TextField)), 'House');
      await tapText(tester, inDialog(find.text(Strings.ok)));
      expect(chip('House', isNew: true), findsOneWidget);

      await accept(tester);
      expect(find.text(Strings.filedIn('Personal › House')), findsOneWidget);
      final tree = await app.actions.loadTree();
      final house = tree.nodes.singleWhere((n) => n.title == 'House');
      expect(house.parentId, personal);
      expect(house.type, NodeType.project);
      final item = tree.nodes.singleWhere(
        (n) => n.title == 'Pay Kumar for the plumbing',
      );
      expect(item.parentId, house.id);
      expect(item.type, NodeType.task);
      final rules = await suggestOf(app).rules();
      expect(
        rules.where((r) => r.pattern == 'kumar' && r.nodeId == personal),
        hasLength(1),
      );

      // The next capture naming Kumar goes to Personal at once.
      await capturesOf(app).add('Call Kumar back');
      await tester.pumpAndSettle();
      expect(chip('Personal', isNew: false), findsOneWidget);
    });

    testSahai('AT-141 Accept all files every piece and makes one new domain '
        'for them all', (tester) async {
      final app = TestApp();
      await capturesOf(app)
          .add('Book dentist appointment\nRefill the prescription');
      await pumpSahai(tester, app: app, tab: Strings.capture);
      expect(find.byType(SuggestionCard), findsNWidgets(2));
      // Two pieces, so each card shows its own title.
      expect(find.text('Refill the prescription'), findsOneWidget);

      await tapText(tester, find.text(Strings.acceptAll));
      expect(find.text(Strings.filedCount(2)), findsOneWidget);
      expect(find.text(Strings.nothingCaptured), findsOneWidget);
      final tree = await app.actions.loadTree();
      expect(tree.roots.map((d) => d.title), ['Health']);
      final stream = tree.childrenOf(tree.roots.single.id).single;
      expect(tree.childrenOf(stream.id).map((n) => n.title), [
        'Book dentist appointment',
        'Refill the prescription',
      ]);

      await tester.tap(find.text(Strings.undo));
      await tester.pumpAndSettle();
      expect((await app.actions.loadTree()).nodes, isEmpty);
      expect(find.byType(SuggestionCard), findsNWidgets(2));
    });

    testSahai('Rename changes the title the item gets', (tester) async {
      final app = TestApp();
      await capturesOf(app).add('Book dentist appointment');
      await pumpSahai(tester, app: app, tab: Strings.capture);

      await tapText(tester, find.text(Strings.rename));
      await tester.enterText(inDialog(find.byType(TextField)), 'Dentist');
      await tapText(tester, inDialog(find.text(Strings.ok)));
      expect(find.text('Dentist'), findsOneWidget);
      await accept(tester);
      final tree = await app.actions.loadTree();
      expect(tree.nodes.where((n) => n.title == 'Dentist'), hasLength(1));
    });

    testSahai('AT-137 where Sahai is trusted, Save files it on its own with '
        'Undo; with the setting off it asks', (tester) async {
      final app = TestApp();
      final s = await SampleTree.create(app);
      await trustIn(app, s.domain, s.project, 'Biztras', 'Website relaunch');
      await pumpSahai(tester, app: app, tab: Strings.capture);

      await tester.enterText(find.byType(TextField), 'Website relaunch FAQ');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, Strings.save));
      await tester.pumpAndSettle();
      expect(
        find.text(Strings.filedIn('Biztras › Website relaunch')),
        findsOneWidget,
      );
      expect(find.text(Strings.nothingCaptured), findsOneWidget);
      final filed = (await app.actions.loadTree()).nodes.singleWhere(
        (n) => n.title == 'Website relaunch FAQ',
      );
      expect(filed.parentId, s.project);

      await tester.tap(find.text(Strings.undo));
      await tester.pumpAndSettle();
      expect(find.text('Website relaunch FAQ'), findsOneWidget);
      expect(find.byType(SuggestionCard), findsOneWidget);

      await saveSettings(app.db, nowMillis: 0, autoFile: false);
      await tester.enterText(
        find.byType(TextField).first,
        'Website relaunch footer',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, Strings.save));
      await tester.pumpAndSettle();
      expect(find.byType(SuggestionCard), findsNWidgets(2));
    });

    testSahai('cards fit at twice the text size', (tester) async {
      final app = TestApp();
      await SampleTree.create(app);
      await capturesOf(app).add('Send invoice\nPlan the team offsite');
      await pumpSahai(tester, app: app, tab: Strings.capture, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.byType(SuggestionCard), findsWidgets);
    });

    testSahai('card buttons and chips are labelled and at least 48 dp', (
      tester,
    ) async {
      final app = TestApp();
      await SampleTree.create(app);
      await capturesOf(app).add('Send invoice\nPlan the team offsite');
      await pumpSahai(tester, app: app, tab: Strings.capture);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  });

  group('What Sahai has learned', () {
    Future<void> openLearned(WidgetTester tester) async {
      await tester.tap(find.byTooltip(Strings.settings));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(Strings.learnedTitle),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tapText(tester, find.text(Strings.learnedTitle));
    }

    testSahai('AT-142 the switch, trust per domain, the rules, and Forget', (
      tester,
    ) async {
      final app = TestApp();
      final s = await SampleTree.create(app);
      await trustIn(app, s.domain, s.project, 'Biztras', 'Website relaunch');
      await suggestOf(app).addRule('Aslam', s.stream);
      await pumpSahai(tester, app: app);
      await openLearned(tester);

      expect(
        find.text(Strings.trustLine(10, 10, trusted: true)),
        findsOneWidget,
      );
      final ruleText = Strings.keywordRule('aslam', 'Biztras › Client admin');
      expect(find.text(ruleText), findsOneWidget);
      expect(find.text(Strings.manualRule), findsOneWidget);

      await tapText(tester, find.text(Strings.autoFile));
      expect((await readSettings(app.db)).autoFile, isFalse);

      await tapText(tester, find.text(ruleText));
      expect((await suggestOf(app).rules()).single.enabled, isFalse);

      await tapText(tester, find.byTooltip(Strings.deleteRule(ruleText)));
      expect(find.text(ruleText), findsNothing);
      await tester.tap(find.text(Strings.undo));
      await tester.pumpAndSettle();
      expect(find.text(ruleText), findsOneWidget);

      await tapText(tester, find.text(Strings.addRule));
      await tester.enterText(inDialog(find.byType(TextField)), 'Rahul');
      await tapText(tester, inDialog(find.text('Biztras › Website relaunch')));
      await tapText(tester, inDialog(find.text(Strings.add)));
      expect(
        find.text(Strings.keywordRule('rahul', 'Biztras › Website relaunch')),
        findsOneWidget,
      );

      await tapText(tester, find.text(Strings.forgetLearning));
      expect(find.text(Strings.forgetTitle), findsOneWidget);
      await tapText(tester, inDialog(find.text(Strings.forget)));
      expect(find.text(Strings.forgotten), findsOneWidget);
      expect(await suggestOf(app).corrections(), isEmpty);
      // Rules the user added stay.
      expect(await suggestOf(app).rules(), hasLength(2));
      // The screen is long since M10: back up to the trust rows.
      await tester.scrollUntilVisible(
        find.text(Strings.trustLine(0, 0, trusted: false)),
        -200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        find.text(Strings.trustLine(0, 0, trusted: false)),
        findsOneWidget,
      );
    });

    testSahai('the screen fits at twice the text size', (tester) async {
      final app = TestApp();
      final s = await SampleTree.create(app);
      await suggestOf(app).addRule('Aslam', s.stream);
      await pumpSahai(tester, app: app, textScale: 2);
      await openLearned(tester);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  });
}
