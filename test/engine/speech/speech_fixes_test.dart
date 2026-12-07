import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/engine/speech/speech_fixes.dart';
import 'package:sahai/engine/suggest/model.dart';

/// Fixing what speech recognition gets wrong (M10, E-026).
void main() {
  SpeechFix fix(String heard, String meant, {bool enabled = true}) => SpeechFix(
    id: heard,
    heard: heard,
    meant: meant,
    source: RuleSource.learned,
    enabled: enabled,
  );

  group('applying fixes', () {
    test('AT-147 whole words, any case, letters spoken apart or '
        'together', () {
      final fixes = [fix('s i o', 'SEO')];
      for (final heard in ['S I O', 's.i.o', 'SIO', 'Sio']) {
        final r = applyFixes('Write the $heard report', fixes);
        expect(r.text, 'Write the SEO report', reason: heard);
        expect(r.applied.single.original, heard);
        expect(r.applied.single.replacement, 'SEO');
      }
      expect(applyFixes('Visit Siobhan', fixes).text, 'Visit Siobhan');
    });

    test('longest first, switched-off fixes skipped, nothing applied when '
        'already right', () {
      final r = applyFixes('Ask puja about the puja room', [
        fix('puja', 'Pooja'),
        fix('puja room', 'pooja room'),
        fix('ask', 'Task', enabled: false),
      ]);
      expect(r.text, 'Ask Pooja about the pooja room');
      expect(r.applied, hasLength(2));
      expect(applyFixes('SEO', [fix('seo', 'SEO')]).applied, isEmpty);
    });
  });

  group('learning fixes from an edit', () {
    test('AT-148 a misheard word swapped for one that sounds like it', () {
      expect(learnFixes('Write the Sio report', 'Write the SEO report'), [
        (heard: 'sio', meant: 'SEO'),
      ]);
      expect(learnFixes('Call puja', 'Call Pooja.'), [
        (heard: 'puja', meant: 'Pooja'),
      ]);
      expect(learnFixes('Fix the s e o tags', 'Fix the SEO tags'), [
        (heard: 's e o', meant: 'SEO'),
      ]);
      expect(learnFixes('check seo', 'check SEO'), [
        (heard: 'seo', meant: 'SEO'),
      ]);
    });

    test('a rewrite, an addition or a removal teaches nothing', () {
      expect(learnFixes('Call the bank', 'Email the bank'), isEmpty);
      expect(learnFixes('Call the bank', 'Call the bank tomorrow'), isEmpty);
      expect(learnFixes('Call the bank now', 'Call the bank'), isEmpty);
      expect(learnFixes('Call the bank', 'Call the bank'), isEmpty);
      expect(
        learnFixes('one two three four five', 'six seven eight nine ten'),
        isEmpty,
      );
    });
  });

  test('sounds alike: same letters, or close spelling', () {
    expect(soundsAlike('S E O', 'SEO'), isTrue);
    expect(soundsAlike('Sio', 'SEO'), isTrue);
    expect(soundsAlike('Puja', 'Pooja'), isTrue);
    expect(soundsAlike('call', 'email'), isFalse);
    expect(soundsAlike('', 'x'), isFalse);
  });
}
