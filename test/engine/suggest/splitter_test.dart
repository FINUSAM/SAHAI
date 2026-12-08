import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/engine/suggest/splitter.dart';

/// Smart capture's splitter (M9, decision record 0011).
void main() {
  test('AT-134 a brain dump becomes one item per to-do', () {
    expect(
      splitCapture(
        'Email the designer, pay the card bill and book the dentist',
      ),
      ['Email the designer', 'Pay the card bill', 'Book the dentist'],
    );
  });

  test('lines, bullets and numbers each make an item', () {
    expect(splitCapture('- buy milk\n* call Rahul\n3) renew passport\n\n'), [
      'Buy milk',
      'Call Rahul',
      'Renew passport',
    ]);
  });

  test('";", "and then" and "also" split; sentences split', () {
    expect(splitCapture('call mum; water the plants'), [
      'Call mum',
      'Water the plants',
    ]);
    expect(splitCapture('finish the slides and then send them to Priya'), [
      'Finish the slides',
      'Send them to Priya',
    ]);
    expect(splitCapture('Draft the proposal. Book a room for Friday.'), [
      'Draft the proposal',
      'Book a room for Friday',
    ]);
    expect(splitCapture('pick up the dry cleaning also pay rent'), [
      'Pick up the dry cleaning',
      'Pay rent',
    ]);
  });

  test('"and" between things, not to-dos, keeps one item', () {
    expect(splitCapture('call mum and dad'), ['Call mum and dad']);
    expect(splitCapture('buy bread, eggs and milk'), [
      'Buy bread, eggs and milk',
    ]);
  });

  test('a single thought stays whole and empty pieces are dropped', () {
    expect(splitCapture('Website launch ideas'), ['Website launch ideas']);
    expect(splitCapture(' ;  \n - '), isEmpty);
  });

  group('Join and Split rules the user teaches (E-028)', () {
    SplitRule join(String pattern) =>
        SplitRule(kind: SplitRuleKind.join, pattern: pattern);
    SplitRule split(String pattern) =>
        SplitRule(kind: SplitRuleKind.split, pattern: pattern);

    test('a join keeps two pieces together whatever stands between '
        'them', () {
      const text = 'Call mom. Also I need to tell her about dinner.';
      expect(splitCapture(text), [
        'Call mom',
        'I need to tell her about dinner',
      ]);
      expect(splitCapture(text, rules: [join('call tell')]), [
        'Call mom. Also I need to tell her about dinner',
      ]);
      expect(
        splitCapture(
          'Call mom and ask her about dinner',
          rules: [join('call ask')],
        ),
        ['Call mom and ask her about dinner'],
      );
      // Only that pair: calling and paying still split.
      expect(splitCapture('Call mom and pay rent', rules: [join('call ask')]), [
        'Call mom',
        'Pay rent',
      ]);
    });

    test('a join never crosses a line the user started', () {
      expect(
        splitCapture(
          'call mom\ntell her about dinner',
          rules: [join('call tell')],
        ),
        ['Call mom', 'Tell her about dinner'],
      );
    });

    test('a split word starts a new item after "and", "also" or a '
        'comma', () {
      const text = 'call mom and also i need to tell Priya about the deck';
      expect(splitCapture(text), [
        'Call mom and also I need to tell Priya about the deck',
      ]);
      expect(splitCapture(text, rules: [split('tell')]), [
        'Call mom',
        'I need to tell Priya about the deck',
      ]);
    });

    test('an exact split cuts that capture where the user said', () {
      expect(splitCapture('call mom pay rent'), ['Call mom pay rent']);
      expect(
        splitCapture(
          'call mom pay rent',
          rules: [split('call mom pay rent|2')],
        ),
        ['Call mom', 'Pay rent'],
      );
    });

    test('the newest rule wins when a join and a split disagree', () {
      const text = 'Call mom and ask her about dinner';
      expect(splitCapture(text, rules: [split('ask'), join('call ask')]), [
        'Call mom',
        'Ask her about dinner',
      ]);
      expect(splitCapture(text, rules: [join('call ask'), split('ask')]), [
        'Call mom and ask her about dinner',
      ]);
    });

    test('pieces say how they began, so only pieces that the splitter '
        'cut can be joined', () {
      final pieces = splitPieces('Call mom and pay rent\nbuy milk');
      expect(pieces.map((p) => (p.text, p.joinable)), [
        ('Call mom', false),
        ('Pay rent', true),
        ('Buy milk', false),
      ]);
      expect(pieces[1].lead, 'pay');
      expect(pieces[0].lead, 'call');
    });

    test('the lead word skips filler', () {
      expect(leadWord('and also I need to tell her'), 'tell');
      expect(leadWord("Don't forget to pay rent"), 'pay');
      expect(leadWord('  '), isNull);
    });
  });
}
