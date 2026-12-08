import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The hand-written hard cases the split models are scored on (M11). They
/// are never used for training, so they must stay well-formed: every item is
/// a run of the capture's own words, in order.
void main() {
  List<String> words(String text) => [
    for (final w in text.split(RegExp(r'\s+')))
      if (w.toLowerCase().replaceAll(RegExp('[^0-9a-z]'), '') case final n
          when n.isNotEmpty)
        n,
  ];

  final cases = [
    for (final line in File(
      'test/fixtures/split_hard_cases.jsonl',
    ).readAsLinesSync())
      if (line.trim().isNotEmpty) jsonDecode(line) as Map<String, dynamic>,
  ];

  test('there are about 400 cases, with one-item and many-item captures', () {
    expect(cases.length, greaterThanOrEqualTo(400));
    final sizes = cases.map((c) => (c['items'] as List).length).toList();
    expect(sizes.where((n) => n == 1).length, greaterThan(150));
    expect(sizes.where((n) => n > 1).length, greaterThan(150));
  });

  test('every item is a run of the capture\'s own words, in order', () {
    for (final c in cases) {
      final text = words(c['text'] as String);
      var pos = 0;
      for (final item in (c['items'] as List).cast<String>()) {
        final target = words(item);
        expect(target, isNotEmpty, reason: c['text'] as String);
        var found = -1;
        for (var s = pos; s + target.length <= text.length; s++) {
          if (listEquals(text.sublist(s, s + target.length), target)) {
            found = s;
            break;
          }
        }
        expect(found, isNot(-1), reason: '$item in ${c['text']}');
        pos = found + target.length;
      }
    }
  });

  test('the owner\'s two examples are in, with the right answers', () {
    Map<String, dynamic> find(String text) =>
        cases.firstWhere((c) => c['text'] == text);
    expect(find('call mom and also i need to tell her about dinner')['items'], [
      'call mom and also i need to tell her about dinner',
    ]);
    expect(find('Call mom. Also I need to tell her about dinner.')['items'], [
      'Call mom. Also I need to tell her about dinner',
    ]);
    expect(find('Call mom and pay rent')['items'], ['Call mom', 'Pay rent']);
  });
}

bool listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
