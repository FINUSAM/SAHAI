import 'text.dart';

/// Cuts a brain dump into separate items (M9, decision record 0011): one per
/// line, bullet or number, at ";", "and then" and the end of a sentence, and
/// at a comma, "and" or "also" when the next words start a new to-do with a
/// task verb ("Email the designer, pay the card bill and book the dentist"
/// makes three).
///
/// Rules, not a model: a capture the rules can't split stays one item. The
/// user can join two cards or split one, and Sahai keeps that as a
/// [SplitRule] for next time (E-028).
List<String> splitCapture(String capture, {List<SplitRule> rules = const []}) =>
    [for (final p in splitPieces(capture, rules: rules)) p.text];

/// How a [Piece] began.
enum Joint {
  /// The first piece of a line the user started: a new line, bullet or
  /// number. Never joined by a rule.
  line,

  /// Cut at ";", "and then" or the end of a sentence.
  hard,

  /// Cut at a comma, "and" or "also" before a new to-do.
  soft,

  /// Cut where the user said, inside words that had no joint.
  exact,
}

/// One item of a capture, tidied as a title.
class Piece {
  const Piece({required this.text, required this.joint, required this.lead});

  final String text;
  final Joint joint;

  /// The word that says what the piece is about (see [leadWord]).
  final String? lead;

  /// Whether the splitter cut this piece from the one before, so the user
  /// can join them back.
  bool get joinable => joint != Joint.line;
}

enum SplitRuleKind { join, split }

/// What the user taught by joining or splitting cards (E-028).
///
/// - A join's pattern is two lead words, "call tell": a piece that starts
///   with the second stays with one that starts with the first.
/// - A split's pattern is either one lead word, "tell", which starts a new
///   item at any joint (a comma, "and", "also", ";" or a full stop), or
///   exact words and a position,
///   "call mom pay rent|2", which cuts those words before the third.
class SplitRule {
  const SplitRule({required this.kind, required this.pattern});

  final SplitRuleKind kind;
  final String pattern;

  /// The exact words and the index of the word that starts the new item,
  /// or null for a one-word split or a join.
  ({List<String> words, int at})? get exact {
    final bar = pattern.indexOf('|');
    if (kind != SplitRuleKind.split || bar < 0) return null;
    final at = int.tryParse(pattern.substring(bar + 1));
    final words = pattern.substring(0, bar).split(' ');
    if (at == null || at < 1 || at >= words.length) return null;
    return (words: words, at: at);
  }
}

/// Words people put before what they mean to do: "also I need to", "don't
/// forget to".
// dart format off
const _filler = {
  'and', 'also', 'plus', 'then', 'so', 'but', 'i', 'im', 'ill', 'we', 'need',
  'needs', 'to', 'have', 'has', 'got', 'gotta', 'should', 'must', 'will',
  'want', 'wanna', 'going', 'gonna', 'please', 'pls', 'dont', 'forget',
  'remember', 'ok', 'okay', 'oh',
};
// dart format on

/// The first word of [text] that isn't filler, normalised: "tell" for "and
/// also I need to tell her". Null when there's none.
String? leadWord(String text) {
  for (final word in normalize(text).split(' ')) {
    if (word.isNotEmpty && !_filler.contains(word)) return word;
  }
  return null;
}

/// [splitCapture] with how each piece began.
List<Piece> splitPieces(String capture, {List<SplitRule> rules = const []}) {
  final pieces = <Piece>[];
  for (final line in capture.split(RegExp(r'[\r\n]+'))) {
    final text = line.replaceFirst(RegExp(r'^\s*(?:[-*•·]+|\d+[.)])\s*'), '');
    var joint = Joint.line;
    var start = 0;
    void add(int end, Joint next) {
      final raw = text.substring(start, end);
      final clean = _tidy(raw);
      if (clean.isNotEmpty) {
        pieces.add(Piece(text: clean, joint: joint, lead: leadWord(raw)));
        joint = next;
      } else if (joint == Joint.line) {
        // An empty start keeps the line's own joint for the first real piece.
      } else {
        joint = next;
      }
    }

    for (final cut in _cuts(text, rules)) {
      if (cut.start < start) continue;
      final before = leadWord(text.substring(start, cut.start));
      final after = text.substring(cut.end);
      if (!_shouldCut(cut, before, after, rules)) continue;
      add(cut.start, cut.joint);
      start = cut.end;
    }
    add(text.length, Joint.line);
  }
  return pieces;
}

typedef _Cut = ({int start, int end, Joint joint, SplitRule? exact});

/// Every place [text] might be cut, in order.
List<_Cut> _cuts(String text, List<SplitRule> rules) {
  final cuts = <_Cut>[
    for (final m in RegExp(
      r';|\band then\b|(?<=[.!?])\s+(?=[A-Z])',
      caseSensitive: false,
    ).allMatches(text))
      (start: m.start, end: m.end, joint: Joint.hard, exact: null),
    for (final m in RegExp(
      r',\s*(?:and\s+)?|\s+and\s+|\s+also\s+',
    ).allMatches(text))
      (start: m.start, end: m.end, joint: Joint.soft, exact: null),
  ];
  final words = [
    for (final m in RegExp(r'\S+').allMatches(text))
      (word: _word(m.group(0)!), start: m.start, end: m.end),
  ];
  for (final rule in rules) {
    final exact = rule.exact;
    if (exact == null) continue;
    final n = exact.words.length;
    for (var i = 0; i + n <= words.length; i++) {
      var same = true;
      for (var k = 0; k < n && same; k++) {
        same = words[i + k].word == exact.words[k];
      }
      if (!same) continue;
      final left = words[i + exact.at - 1];
      final right = words[i + exact.at];
      cuts.add((
        start: left.end,
        end: right.start,
        joint: Joint.exact,
        exact: rule,
      ));
    }
  }
  cuts.sort((a, b) => a.start.compareTo(b.start));
  return cuts;
}

/// The newest rule that speaks to this cut decides; without one, a hard
/// joint cuts and a soft one cuts before a task verb.
bool _shouldCut(_Cut cut, String? before, String after, List<SplitRule> rules) {
  final next = leadWord(after);
  for (final rule in rules) {
    switch (rule.kind) {
      case SplitRuleKind.join:
        if (before != null && next != null && rule.pattern == '$before $next') {
          return false;
        }
      case SplitRuleKind.split:
        if (identical(rule, cut.exact)) return true;
        if (cut.joint != Joint.exact &&
            rule.exact == null &&
            rule.pattern == next) {
          return true;
        }
    }
  }
  return switch (cut.joint) {
    Joint.hard => true,
    Joint.soft => taskVerbs.contains(normalize(after).split(' ').first),
    Joint.exact || Joint.line => false,
  };
}

/// The words of [text] as the user sees them: each run of non-spaces.
List<String> displayWords(String text) => [
  for (final m in RegExp(r'\S+').allMatches(text)) m.group(0)!,
];

/// The pattern of an exact split: [text]'s words, and the new item starting
/// at word [at] of [displayWords].
String exactSplitPattern(String text, int at) =>
    '${displayWords(text).map(_word).join(' ')}|$at';

/// One word, normalised and kept as one ("wi-fi" is "wifi").
String _word(String token) => normalize(token).replaceAll(' ', '');

String _tidy(String item) {
  var clean = item.trim();
  clean = clean.replaceFirst(
    RegExp(r'^(?:and|also|then|plus)\s+', caseSensitive: false),
    '',
  );
  clean = clean.replaceFirst(RegExp(r'[\s.,;:!]+$'), '');
  // A lone "i" is how phone keyboards and speech often leave "I".
  clean = clean.replaceAll(RegExp(r'\bi\b'), 'I');
  return sentenceCase(clean);
}
