import 'package:flutter/material.dart';

import '../../app/app_platform.dart';
import '../../shared/strings.dart';

/// The full privacy policy (M8 frame 7, AT-122), opened from About. Plain
/// text in the app, so it reads the same offline and Sahai never needs to
/// open a browser.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleMedium;
    Widget section(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Semantics(header: true, child: Text(text, style: heading)),
    );
    Widget lines(List<String> lines) => lines.length == 1
        ? Text(lines.single)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ExcludeSemantics(child: Text('•  ')),
                      Expanded(child: Text(line)),
                    ],
                  ),
                ),
            ],
          );
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.privacyPolicy)),
      // The list sets its own padding, which drops Flutter's automatic room
      // for the navigation bar, so SafeArea puts it back.
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(
              Strings.privacyUpdated,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              Strings.privacySummary,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final (title, body) in Strings.privacySections) ...[
              section(title),
              lines(body),
            ],
            section(Strings.privacyContactHeading),
            Text(Strings.privacyContact(feedbackAddress)),
          ],
        ),
      ),
    );
  }
}
