import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/app/app_platform.dart';
import 'package:sahai/features/settings/privacy_screen.dart';
import 'package:sahai/shared/sahai_icon.dart';
import 'package:sahai/shared/strings.dart';

import '../helpers.dart';
import '../widget_helpers.dart';

/// M8 frames 6 and 7: About's Privacy policy row and the full policy in the
/// app (AT-122). Local time, as on the phone: Tuesday, Nov 3, 3:00 PM.
void main() {
  /// The largest font Android offers is 200%.
  const largest = 2.0;

  Future<void> openAbout(WidgetTester tester, {double textScale = 1}) async {
    final app = TestApp(clock: TestClock(DateTime(2026, 11, 3, 15)));
    await SampleTree.create(app);
    await pumpSahai(tester, app: app, textScale: textScale);
    await tester.tap(find.byTooltip(Strings.settings));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(Strings.aboutSahai),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // The whole row, not just its edge, so the tap lands on it.
    await tester.ensureVisible(find.text(Strings.aboutSahai));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.aboutSahai));
    await tester.pumpAndSettle();
  }

  Future<void> openPrivacy(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text(Strings.privacyPolicy),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // The whole row, not just its edge, so the tap lands on it.
    await tester.ensureVisible(find.text(Strings.privacyPolicy));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.privacyPolicy));
    await tester.pumpAndSettle();
  }

  Future<void> checkGuidelines(WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  }

  testSahai('About shows icon B as the logo', (tester) async {
    await openAbout(tester);
    expect(find.byType(SahaiIcon), findsOneWidget);
  });

  testSahai('AT-122 About links the privacy policy, above the licences', (
    tester,
  ) async {
    await openAbout(tester);
    await tester.scrollUntilVisible(
      find.text(Strings.licences),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(Strings.privacyPolicyHint), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(Strings.privacyPolicy)).dy,
      lessThan(tester.getTopLeft(find.text(Strings.licences)).dy),
    );
    await openPrivacy(tester);
    expect(find.byType(PrivacyScreen), findsOneWidget);
  });

  testSahai('the privacy policy shows every section, its web address and '
      'the feedback address', (tester) async {
    await openAbout(tester);
    await openPrivacy(tester);
    expect(find.text(Strings.privacyUpdated), findsOneWidget);
    expect(find.textContaining(Strings.privacyWebAddress), findsOneWidget);
    expect(find.text(Strings.privacySummary), findsOneWidget);
    // The policy's own list: the screens under it have lists too.
    final list = find
        .descendant(
          of: find.byType(PrivacyScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    // scrollUntilVisible ends on a jump with no new frame, so each check
    // draws one before the next starts from the right place.
    Future<void> show(String text) async {
      await tester.scrollUntilVisible(find.text(text), 200, scrollable: list);
      await tester.pumpAndSettle();
    }

    for (final (title, lines) in Strings.privacySections) {
      await show(title);
      for (final line in lines) {
        await show(line);
      }
    }
    await tester.scrollUntilVisible(
      find.text(Strings.privacyContact(feedbackAddress)),
      200,
      scrollable: list,
    );
    expect(find.text(Strings.privacyContactHeading), findsOneWidget);
  });

  testSahai('the last line of About and the privacy policy clears the '
      "phone's navigation bar", (tester) async {
    // A gesture or button bar at the bottom, as on the Samsung A15.
    tester.view.padding = const FakeViewPadding(bottom: 144);
    addTearDown(tester.view.resetPadding);
    Future<void> expectClear(Finder last) async {
      // pumpSahai sets the phone's size, so measure after it.
      final ratio = tester.view.devicePixelRatio;
      final bar = tester.view.padding.bottom / ratio;
      final screen = tester.view.physicalSize.height / ratio;
      await tester.scrollUntilVisible(
        last,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      // Scrolled as far as it goes, the last line must end above the bar.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(screen - bar));
    }

    await openAbout(tester, textScale: largest);
    await expectClear(find.text(Strings.licences));
    await openPrivacy(tester);
    await expectClear(find.text(Strings.privacyContact(feedbackAddress)));
  });

  testSahai('the privacy policy works at the largest font, with labelled '
      'buttons and nothing cut off', (tester) async {
    await openAbout(tester, textScale: largest);
    await checkGuidelines(tester);
    await openPrivacy(tester);
    await checkGuidelines(tester);
    await tester.scrollUntilVisible(
      find.text(Strings.privacyContact(feedbackAddress)),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(Strings.aboutSahai), findsOneWidget);
  });
}
