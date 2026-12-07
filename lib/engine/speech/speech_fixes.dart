import 'dart:math';

import '../suggest/model.dart';
import '../suggest/similarity.dart';
import '../suggest/text.dart';

/// A word or phrase speech recognition keeps getting wrong, and what the
/// user meant (M10, E-026): "S I O" → "SEO". Plain Dart, on the phone.
class SpeechFix {
  const SpeechFix({
    required this.id,
    required this.heard,
    required this.meant,
    required this.source,
    this.enabled = true,
  });

  final String id;

  /// What the recogniser wrote, normalised (see [normalize]).
  final String heard;

  /// What the user wants instead, exactly as they wrote it.
  final String meant;

  /// Learned from an edit after speaking, or added or edited by the user.
  final RuleSource source;
  final bool enabled;
}

/// One fix made to recognised text, so it can be shown and taken back.
class AppliedFix {
  const AppliedFix({
    required this.fixId,
    required this.original,
    required this.replacement,
  });

  final String fixId;

  /// The words as recognised: "S I O".
  final String original;

  /// What they became: "SEO".
  final String replacement;
}

/// [text] with every switched-on fix made, longest first, as whole words
/// and ignoring case: "Write the S I O report" → "Write the SEO report".
({String text, List<AppliedFix> applied}) applyFixes(
  String text,
  Iterable<SpeechFix> fixes,
) {
  final ordered = [
    for (final f in fixes)
      if (f.enabled && f.heard.isNotEmpty) f,
  ]..sort((a, b) => b.heard.length.compareTo(a.heard.length));
  var out = text;
  final applied = <AppliedFix>[];
  for (final f in ordered) {
    final pattern = RegExp(
      '(?<![A-Za-z0-9])'
      '${f.heard.split(' ').map(RegExp.escape).join(r"[\s.\-']*")}'
      '(?![A-Za-z0-9])',
      caseSensitive: false,
    );
    out = out.replaceAllMapped(pattern, (m) {
      final original = m.group(0)!;
      if (original == f.meant) return original;
      applied.add(
        AppliedFix(fixId: f.id, original: original, replacement: f.meant),
      );
      return f.meant;
    });
  }
  return (text: out, applied: applied);
}

/// The longest run of words a learned fix can cover on either side.
const maxFixWords = 3;

/// Fixes worth learning from the user editing [dictated] (what speech gave
/// them, after the fixes already known) into [saved] (what they kept).
///
/// Words that were swapped, one to three for one to three, become a fix
/// when the new words sound like the old ones: the same letters ("seo" →
/// "SEO", "S E O" → "SEO") or close spelling ("Sio" → "SEO", "Puja" →
/// "Pooja"). A rewrite ("call" → "email") is a change of mind, not a
/// mishearing, so it teaches nothing. Words only added or only removed
/// teach nothing either.
List<({String heard, String meant})> learnFixes(String dictated, String saved) {
  final a = _words(dictated);
  final b = _words(saved);
  final out = <({String heard, String meant})>[];
  var i = 0;
  var j = 0;
  final lcs = _lcsTable(a, b);
  final gone = <String>[];
  final added = <String>[];

  void flush() {
    if (gone.isNotEmpty &&
        added.isNotEmpty &&
        gone.length <= maxFixWords &&
        added.length <= maxFixWords) {
      final heard = gone.join(' ');
      final meant = added.join(' ');
      if (heard != meant &&
          soundsAlike(heard, meant) &&
          !out.any((f) => f.heard == normalize(heard))) {
        out.add((heard: normalize(heard), meant: meant));
      }
    }
    gone.clear();
    added.clear();
  }

  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && _same(a[i], b[j])) {
      flush();
      i++;
      j++;
    } else if (j < b.length &&
        (i == a.length || lcs[i][j + 1] >= lcs[i + 1][j])) {
      added.add(b[j++]);
    } else {
      gone.add(a[i++]);
    }
  }
  flush();
  return [
    for (final f in out)
      if (f.heard.isNotEmpty && f.meant.isNotEmpty) f,
  ];
}

/// Whether [heard] and [meant] could be the same spoken words: the same
/// letters, or a spelling within about two letters in five.
bool soundsAlike(String heard, String meant) {
  final x = heard.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  final y = meant.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  if (x.isEmpty || y.isEmpty) return false;
  if (x == y) return true;
  final allowed = max(1, (max(x.length, y.length) * 0.4).floor());
  return editDistance(x, y) <= allowed;
}

/// Words as written, without the punctuation around them.
List<String> _words(String text) => [
  for (final w in text.trim().split(RegExp(r'\s+')))
    if (w.replaceAll(RegExp(r"^[^\w]+|[^\w]+$"), '') case final c
        when c.isNotEmpty)
      c,
];

/// Exactly the same word: a change of case is a fix ("seo" → "SEO").
bool _same(String x, String y) => x == y;

/// Longest common subsequence lengths of the suffixes of [a] and [b].
List<List<int>> _lcsTable(List<String> a, List<String> b) {
  final t = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      t[i][j] = _same(a[i], b[j])
          ? t[i + 1][j + 1] + 1
          : max(t[i + 1][j], t[i][j + 1]);
    }
  }
  return t;
}
