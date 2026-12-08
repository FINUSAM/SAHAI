import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/actions/capture_actions.dart';
import 'package:sahai/actions/connection_actions.dart';
import 'package:sahai/actions/speech_fix_actions.dart';
import 'package:sahai/actions/suggest_actions.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/features/capture/suggestion_cards.dart';
import 'package:sahai/shared/strings.dart';

import '../helpers.dart';
import '../widget_helpers.dart';

/// M10's screens: Join and Split on the cards (E-028), "Because of" and the
/// person's places first (E-024), and the people, split rules and speech
/// fixes in What Sahai has learned (E-024, E-025, E-028).
void main() {
  CaptureActions capturesOf(TestApp app) =>
      CaptureActions(app.db, clock: app.clock.clock);
  SuggestActions suggestOf(TestApp app) =>
      SuggestActions(app.db, app.actions, clock: app.clock.clock);
  ConnectionActions connectionsOf(TestApp app) =>
      ConnectionActions(app.db, app.actions, clock: app.clock.clock);
  SpeechFixActions fixesOf(TestApp app) =>
      SpeechFixActions(app.db, clock: app.clock.clock);

  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(BottomSheet), matching: finder);
  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(AlertDialog), matching: finder);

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

  Future<void> undo(WidgetTester tester) async {
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
  }

  group('Join and Split on the cards', () {
    testSahai('AT-151 "Join with the one above" makes one card, and Undo '
        'brings two back', (tester) async {
      final app = TestApp();
      await capturesOf(app)
          .add('Call mom. Also I need to tell her about dinner.');
      await pumpSahai(tester, app: app, tab: Strings.capture);
      expect(find.byType(SuggestionCard), findsNWidgets(2));
      // The first card has nothing above it to join.
      expect(find.byTooltip(Strings.moreFor('Call mom')), findsOneWidget);

      await tapText(
        tester,
        find.byTooltip(Strings.moreFor('I need to tell her about dinner')),
      );
      await tapText(tester, find.text(Strings.joinAbove));
      expect(find.byType(SuggestionCard), findsOneWidget);
      expect(find.text(Strings.joined), findsOneWidget);

      await undo(tester);
      expect(find.byType(SuggestionCard), findsNWidgets(2));
      expect(await suggestOf(app).rules(), isEmpty);
    });

    testSahai('AT-152 "Split into two" cuts where the user taps, with '
        'Undo', (tester) async {
      final app = TestApp();
      await capturesOf(app).add('call mom pay rent');
      await pumpSahai(tester, app: app, tab: Strings.capture);
      expect(find.byType(SuggestionCard), findsOneWidget);

      await tapText(
        tester,
        find.byTooltip(Strings.moreFor('Call mom pay rent')),
      );
      expect(find.text(Strings.joinAbove), findsNothing);
      await tapText(tester, find.text(Strings.splitHere));
      expect(find.text(Strings.splitTitle), findsOneWidget);
      await tapText(tester, inDialog(find.widgetWithText(ChoiceChip, 'pay')));
      await tapText(tester, inDialog(find.text(Strings.split)));

      expect(find.byType(SuggestionCard), findsNWidgets(2));
      expect(find.text('Call mom'), findsOneWidget);
      expect(find.text('Pay rent'), findsOneWidget);
      expect(find.text(Strings.splitDone), findsOneWidget);

      await undo(tester);
      expect(find.byType(SuggestionCard), findsOneWidget);
    });
  });

  testSahai('AT-145 the card says which person steered it, and their places '
      'come first in the picker', (tester) async {
    final app = TestApp();
    await SampleTree.create(app);
    final family = await app.actions.create(
      type: NodeType.domain,
      title: 'Family',
    );
    await connectionsOf(app)
        .add(name: 'Sameer', relation: 'father', placeIds: [family]);
    await capturesOf(app).add('Send Sameer the photos');
    await pumpSahai(tester, app: app, tab: Strings.capture);

    expect(find.text(Strings.becauseOf(['Sameer'])), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is LevelChip && w.step?.title == 'Family',
      ),
      findsOneWidget,
    );

    await tapText(
      tester,
      find.byWidgetPredicate(
        (w) => w is LevelChip && w.level == Strings.domainLevel,
      ),
    );
    final options = tester
        .widgetList<ListTile>(inSheet(find.byType(ListTile)))
        .map((t) => (t.title! as Text).data)
        .toList();
    expect(options.first, 'Family');
    expect(options, contains('Biztras'));
  });

  group('What Sahai has learned', () {
    testSahai('AT-149 people: add, give places, change, switch off, delete, '
        'with Undo', (tester) async {
      final app = TestApp();
      await SampleTree.create(app);
      await pumpSahai(tester, app: app);
      await openLearned(tester);
      expect(find.text(Strings.noConnections), findsOneWidget);

      await tapText(tester, find.text(Strings.addConnection));
      final fields = inDialog(find.byType(TextField));
      await tester.enterText(fields.at(0), 'Sameer');
      await tester.enterText(fields.at(1), 'father');
      await tapText(tester, inDialog(find.text(Strings.add)));

      // Its own page opens.
      expect(find.text(Strings.noConnectionPlaces), findsOneWidget);
      await tapText(tester, find.text(Strings.addPlace));
      await tapText(tester, inSheet(find.text('Biztras › Website relaunch')));
      expect(find.text('Biztras › Website relaunch'), findsOneWidget);

      await tapText(
        tester,
        find.byTooltip(Strings.removePlace('Biztras › Website relaunch')),
      );
      expect(find.text(Strings.noConnectionPlaces), findsOneWidget);
      await undo(tester);
      expect(find.text('Biztras › Website relaunch'), findsOneWidget);

      await tapText(
        tester,
        find.text(Strings.connectionTitle('Sameer', 'father')),
      );
      await tester.enterText(
        inDialog(find.byType(TextField)).at(2),
        'Abba, Dad',
      );
      await tapText(tester, inDialog(find.text(Strings.save)));
      expect(
        find.text('Abba, Dad${Strings.separator}${Strings.manualRule}'),
        findsOneWidget,
      );

      await tapText(tester, find.text(Strings.useConnection));
      expect((await connectionsOf(app).load()).single.enabled, isFalse);

      await tapText(tester, find.byTooltip(Strings.deleteConnection));
      expect(find.text(Strings.connectionDeleted), findsOneWidget);
      expect(find.text(Strings.noConnections), findsOneWidget);
      await undo(tester);
      expect(
        find.text(Strings.connectionTitle('Sameer', 'father')),
        findsOneWidget,
      );
      final c = (await connectionsOf(app).load()).single;
      expect(c.otherNames, ['Abba', 'Dad']);
      expect(c.places, hasLength(1));
    });

    testSahai('how captures are split: change, switch off, delete with '
        'Undo', (tester) async {
      final app = TestApp();
      final suggest = suggestOf(app);
      final cards = SuggestActions.pendingPieces(
        'Call mom and ask her about dinner',
        const {},
      );
      await suggest.joinPieces(cards.last.joinTo!, cards.last.piece);
      await pumpSahai(tester, app: app);
      await openLearned(tester);

      final joinText = Strings.joinRule('call', 'ask');
      await tapText(tester, find.text(joinText));
      expect(find.text(Strings.editSplitRule), findsOneWidget);
      await tester.enterText(inDialog(find.byType(TextField)).at(1), 'tell');
      await tapText(tester, inDialog(find.text(Strings.save)));
      final told = Strings.joinRule('call', 'tell');
      expect(find.text(told), findsOneWidget);
      expect((await suggest.rules()).single.source, RuleSource.manual);

      await tapText(
        tester,
        find.descendant(
          of: find.widgetWithText(ListTile, told),
          matching: find.byType(Switch),
        ),
      );
      expect((await suggest.rules()).single.enabled, isFalse);

      await tapText(tester, find.text(told));
      await tapText(tester, inDialog(find.text(Strings.delete)));
      expect(find.text(told), findsNothing);
      await undo(tester);
      expect(find.text(told), findsOneWidget);
    });

    testSahai('AT-148 speech fixes: add, change, switch off, delete with '
        'Undo', (tester) async {
      final app = TestApp();
      await fixesOf(app).learn('Write the Sio report', 'Write the SEO report');
      await pumpSahai(tester, app: app);
      await openLearned(tester);

      final learned = Strings.speechFixText('sio', 'SEO');
      expect(find.text(learned), findsOneWidget);

      await tapText(tester, find.text(Strings.addSpeechFix));
      final fields = inDialog(find.byType(TextField));
      await tester.enterText(fields.at(0), 'pooja');
      await tester.enterText(fields.at(1), 'Puja');
      await tapText(tester, inDialog(find.text(Strings.add)));
      final added = Strings.speechFixText('pooja', 'Puja');
      expect(find.text(added), findsOneWidget);

      await tapText(tester, find.text(learned));
      await tester.enterText(inDialog(find.byType(TextField)).at(0), 'S I O');
      await tapText(tester, inDialog(find.text(Strings.save)));
      final edited = Strings.speechFixText('s i o', 'SEO');
      expect(find.text(edited), findsOneWidget);

      await tapText(
        tester,
        find.descendant(
          of: find.widgetWithText(ListTile, edited),
          matching: find.byType(Switch),
        ),
      );
      expect(
        (await fixesOf(app).load()).firstWhere((f) => f.meant == 'SEO').enabled,
        isFalse,
      );

      await tapText(tester, find.text(added));
      await tapText(tester, inDialog(find.text(Strings.delete)));
      expect(find.text(added), findsNothing);
      await undo(tester);
      expect(find.text(added), findsOneWidget);
    });

    testSahai('the new sections and the person page fit at twice the text '
        'size, with labels for TalkBack', (tester) async {
      final app = TestApp();
      final s = await SampleTree.create(app);
      await connectionsOf(app)
          .add(name: 'Sameer', relation: 'father', placeIds: [s.project]);
      await fixesOf(app).add('sio', 'SEO');
      final cards = SuggestActions.pendingPieces(
        'Call mom and ask her about dinner',
        const {},
      );
      await suggestOf(app).joinPieces(cards.last.joinTo!, cards.last.piece);
      await pumpSahai(tester, app: app, textScale: 2);
      await openLearned(tester);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await tapText(
        tester,
        find.text(Strings.connectionTitle('Sameer', 'father')),
      );
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testSahai('the cards with Join and Split fit at twice the text size', (
      tester,
    ) async {
      final app = TestApp();
      await capturesOf(app)
          .add('Call mom. Also I need to tell her about dinner.');
      await pumpSahai(tester, app: app, tab: Strings.capture, textScale: 2);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  });
}
