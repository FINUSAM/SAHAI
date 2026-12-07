import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/engine/suggest/splitter.dart';

/// Smart capture's splitter (M9, decision record 0011).
void main() {
  test('AT-125 a brain dump becomes one item per to-do', () {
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
}
