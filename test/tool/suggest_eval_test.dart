import 'package:flutter_test/flutter_test.dart';

import '../../tool/suggest_eval.dart';

/// The accuracy tool for real captures (M9): it replays in order, learning
/// as it goes, so the second time a kind of thing comes up it's known.
void main() {
  test('replays from an empty tree and learns from each answer', () {
    final rows = [
      ('Email Aslam about the quote', ['Work', 'Freelance']),
      ('Send Aslam the invoice', ['Work', 'Freelance']),
      ('Book the dentist', ['Health', 'To do']),
      ('Call Aslam back', ['Work', 'Freelance']),
    ];
    final report = replay(rows, {'health/to do'});
    expect(report, contains('4 pieces'));
    // The first Aslam line can't be known; by the last one it is.
    expect(report, contains('Same, second half only:      100%'));
  });
}
