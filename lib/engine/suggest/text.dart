/// Text handling for Smart capture (M9, decision record 0011): the same
/// normalising on every side, so a capture, a title and a learned rule
/// compare like for like. Plain Dart with no language model: English words
/// (E-006), lower case, simple stems.
library;

/// Lower case, letters and digits only, single spaces.
String normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[’']"), '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

/// Words that say little about where something belongs.
// dart format off
const stopWords = {
  'a', 'an', 'the', 'and', 'or', 'but', 'to', 'of', 'in', 'on', 'at', 'for',
  'by', 'with', 'from', 'about', 'into', 'over', 'up', 'down', 'out', 'off',
  'is', 'are', 'was', 'be', 'been', 'it', 'its', 'this', 'that', 'these',
  'those', 'my', 'our', 'your', 'his', 'her', 'their', 'me', 'us', 'him',
  'them', 'i', 'we', 'you', 'he', 'she', 'they', 'some', 'any', 'all', 'do',
  'did', 'does', 'so', 'then', 'also', 'again', 'just', 'need', 'needs',
  'must', 'should', 'will', 'can', 'could', 'would', 'have', 'has', 'had',
  'get', 'got', 'new', 're', 'regarding', 'via', 'as', 'if', 'not', 'no',
  'today', 'tomorrow', 'tonight', 'next', 'week', 'weekend', 'month',
  'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday',
  'sunday', 'morning', 'evening', 'later', 'soon', 'asap', 'before', 'after',
};
// dart format on

/// Verbs that start a to-do. The splitter cuts before them, and they're
/// left out of learned keyword rules because they say what, not where.
// dart format off
const taskVerbs = {
  'email', 'call', 'phone', 'text', 'message', 'pay', 'buy', 'order', 'book',
  'schedule', 'send', 'fix', 'write', 'review', 'read', 'finish', 'prepare',
  'plan', 'clean', 'check', 'renew', 'file', 'submit', 'update', 'draft',
  'meet', 'visit', 'cancel', 'return', 'pick', 'collect', 'ask', 'reply',
  'follow', 'research', 'organise', 'organize', 'sort', 'print', 'sign',
  'post', 'upload', 'install', 'learn', 'practise', 'practice', 'start',
  'set', 'make', 'take', 'bring', 'wash', 'cook', 'water', 'walk', 'go',
  'see', 'talk', 'discuss', 'design', 'test', 'deploy', 'contact', 'remind',
  'transfer', 'apply', 'register', 'open', 'close', 'find', 'share', 'invite',
  'confirm', 'arrange', 'replace', 'repair', 'charge', 'top', 'clear', 'tidy',
  'move', 'refill', 'try', 'look',
};
// dart format on

/// A light stem, so "bills" meets "bill" and "meetings" meets "meeting".
/// Deliberately crude: it only has to be the same on both sides.
String stem(String word) {
  if (word.length > 5 && word.endsWith('ing')) {
    final base = word.substring(0, word.length - 3);
    // "running" → "run", "swimming" → "swim", but "falling" stays "fall".
    final last = base[base.length - 1];
    return base.length > 2 &&
            last == base[base.length - 2] &&
            !'lsz'.contains(last)
        ? base.substring(0, base.length - 1)
        : base;
  }
  if (word.length > 4 && word.endsWith('ies')) {
    return '${word.substring(0, word.length - 3)}y';
  }
  if (word.length > 4 && word.endsWith('ed')) {
    return word.substring(0, word.length - 2);
  }
  if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) {
    return word.substring(0, word.length - 1);
  }
  return word;
}

/// The meaningful words of [text], stemmed, in order.
List<String> tokens(String text) => [
  for (final word in normalize(text).split(' '))
    if (word.isNotEmpty && !stopWords.contains(word)) stem(word),
];

/// [tokens] plus each pair of neighbours ("website_launch"), so a two-word
/// name counts for more than its words apart.
List<String> features(String text) {
  final words = tokens(text);
  return [
    ...words,
    for (var i = 0; i + 1 < words.length; i++) '${words[i]}_${words[i + 1]}',
  ];
}

/// [text] with its first letter in capitals, as titles are shown.
String sentenceCase(String text) {
  final clean = text.trim();
  if (clean.isEmpty) return clean;
  return clean[0].toUpperCase() + clean.substring(1);
}

/// Whether [phrase] appears in [text] as whole words, after normalising.
/// A possessive counts as the name: "Sameer's" contains "Sameer".
bool containsPhrase(String text, String phrase) {
  final words = normalize(phrase);
  if (words.isEmpty) return false;
  final plain = text.replaceAll(RegExp(r"(?<=[A-Za-z0-9])['’]s\b"), '');
  return ' ${normalize(plain)} '.contains(' $words ');
}
