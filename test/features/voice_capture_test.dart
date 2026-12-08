import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/actions/connection_actions.dart';
import 'package:sahai/actions/speech_fix_actions.dart';
import 'package:sahai/app/speech_input.dart';
import 'package:sahai/engine/node_type.dart';
import 'package:sahai/shared/strings.dart';

import '../helpers.dart';
import '../widget_helpers.dart';

/// Speaking a capture on the Capture tab (M10, E-026), with a pretend
/// recogniser. The real one is checked on the phone (AT-150).
void main() {
  SpeechFixActions fixesOf(TestApp app) =>
      SpeechFixActions(app.db, clock: app.clock.clock);

  Finder box() => find.byType(TextField).first;
  String boxText(WidgetTester tester) =>
      tester.widget<TextField>(box()).controller!.text;

  Future<void> tapMic(WidgetTester tester) async {
    await tester.tap(find.byTooltip(Strings.speak));
    await tester.pumpAndSettle();
  }

  Future<void> hear(WidgetTester tester, TestApp app, SpeechEvent e) async {
    app.speech.hear(e);
    await tester.pumpAndSettle();
  }

  testSahai('no on-device recogniser, no microphone', (tester) async {
    final app = TestApp();
    await pumpSahai(tester, app: app, tab: Strings.capture);
    expect(find.byTooltip(Strings.speak), findsNothing);
  });

  testSahai('AT-147 spoken words fill the box with the fixes made, and Undo '
      'puts back what was heard', (tester) async {
    final app = TestApp()..speech.isAvailable = true;
    await fixesOf(app).add('S I O', 'SEO');
    await pumpSahai(tester, app: app, tab: Strings.capture);

    await tester.enterText(box(), 'Note:');
    await tapMic(tester);
    expect(find.byTooltip(Strings.stopListening), findsOneWidget);
    await hear(tester, app, const SpeechPartial('write the S I'));
    expect(boxText(tester), 'Note: write the S I');
    await hear(tester, app, const SpeechFinal('write the S I O report'));
    expect(boxText(tester), 'Note: write the SEO report');
    expect(find.text(Strings.speechFixed(['"S I O" → SEO'])), findsOneWidget);
    expect(find.byTooltip(Strings.speak), findsOneWidget);

    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(boxText(tester), 'Note: write the S I O report');
  });

  testSahai('AT-148 changing what was heard before Save teaches a fix, with '
      'Undo', (tester) async {
    final app = TestApp()..speech.isAvailable = true;
    await pumpSahai(tester, app: app, tab: Strings.capture);

    await tapMic(tester);
    await hear(tester, app, const SpeechFinal('Write the Sio report'));
    await tester.enterText(box(), 'Write the SEO report');
    await tester.tap(find.widgetWithText(FilledButton, Strings.save));
    await tester.pumpAndSettle();

    expect(find.text(Strings.speechLearned(['"sio" → SEO'])), findsOneWidget);
    expect((await fixesOf(app).load()).single.meant, 'SEO');
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(await fixesOf(app).load(), isEmpty);
  });

  testSahai('the names Sahai knows go to the recogniser as hints', (
    tester,
  ) async {
    final app = TestApp()..speech.isAvailable = true;
    final family = await app.actions.create(
      type: NodeType.domain,
      title: 'Family',
    );
    await ConnectionActions(
      app.db,
      app.actions,
      clock: app.clock.clock,
    ).add(name: 'Sameer', otherNames: ['Abba'], placeIds: [family]);
    await fixesOf(app).add('sio', 'SEO');
    await pumpSahai(tester, app: app, tab: Strings.capture);
    await tapMic(tester);
    expect(
      app.speech.hintsGiven.single,
      containsAll(['Sameer', 'Abba', 'Family', 'SEO']),
    );
  });

  testSahai('a refused microphone, or nothing heard, says so and keeps the '
      'text', (tester) async {
    final app = TestApp()
      ..speech.isAvailable = true
      ..speech.allowed = false;
    await pumpSahai(tester, app: app, tab: Strings.capture);
    await tester.enterText(box(), 'Keep me');
    await tapMic(tester);
    expect(find.text(Strings.micRefused), findsOneWidget);
    expect(boxText(tester), 'Keep me');

    app.speech.allowed = true;
    await tapMic(tester);
    await hear(tester, app, const SpeechPartial('um'));
    await hear(tester, app, const SpeechFailed(SpeechFailure.noMatch));
    expect(find.text(Strings.noSpeechHeard), findsOneWidget);
    expect(boxText(tester), 'Keep me');
  });

  testSahai('the microphone has a label and fits at twice the text size', (
    tester,
  ) async {
    final app = TestApp()..speech.isAvailable = true;
    await pumpSahai(tester, app: app, tab: Strings.capture, textScale: 2);
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}
