import '../tree.dart';
import 'model.dart';
import 'text.dart';

/// A name Sahai knows, usually a person, and the places they belong to
/// (M10, E-024): "Sameer · father → Family, Business › Investor".
///
/// A connection steers suggestions without fixing them: text that names
/// one makes its places likelier, and the rest of the words choose between
/// them, so "Send Sameer the Q3 numbers" goes to Business › Investor and
/// "Sameer's birthday dinner" to Family.
class Connection {
  const Connection({
    required this.id,
    required this.name,
    required this.source,
    this.relation,
    this.otherNames = const [],
    this.places = const [],
    this.enabled = true,
  });

  final String id;

  /// As the user writes it: "Sameer".
  final String name;

  /// What they are to the user, if said: "father", "investor".
  final String? relation;

  /// Other names text may use for them: "Dad", "Abba".
  final List<String> otherNames;
  final List<ConnectionPlace> places;

  /// Learned from what the user filed, or added or edited by the user.
  final RuleSource source;
  final bool enabled;

  /// Every name text can call them by, normalised: the name, the other
  /// names, what they are to the user and that word's usual forms
  /// ("father" also means "dad", "papa", "abba"…).
  Set<String> get callNames => {
    normalize(name),
    for (final n in otherNames) normalize(n),
    if (relation case final r?) ...relationForms(r),
  }..remove('');

  /// Whether [text] names them.
  bool namedIn(String text) => callNames.any((n) => containsPhrase(text, n));

  /// The linked nodes that still exist in [tree].
  List<String> liveNodeIds(Tree tree) => [
    for (final p in places)
      if (tree.contains(p.nodeId)) p.nodeId,
  ];
}

/// One link from a connection to a domain, project, stream or task, by id
/// so it holds through renames and moves.
class ConnectionPlace {
  const ConnectionPlace({
    required this.id,
    required this.nodeId,
    required this.source,
  });

  final String id;
  final String nodeId;
  final RuleSource source;
}

/// The usual words for a relation, so a connection that is someone's
/// "father" is found by "dad" or "abba" too. English plus the family words
/// common in Indian English, which is how the owner writes (E-006 keeps
/// the app in English).
// dart format off
const relationWords = <String, List<String>>{
  'father': ['dad', 'daddy', 'papa', 'pappa', 'abba', 'baba', 'appa', 'pitaji'],
  'mother': ['mum', 'mom', 'mummy', 'mommy', 'mama', 'amma', 'ammi', 'maa'],
  'brother': ['bro', 'bhai', 'bhaiya'],
  'sister': ['sis', 'didi', 'behen'],
  'grandfather': ['grandpa', 'granddad', 'dada', 'nana'],
  'grandmother': ['grandma', 'granny', 'dadi', 'nani'],
  'wife': ['missus'],
  'husband': ['hubby'],
  'aunt': ['aunty', 'auntie', 'chachi', 'mami', 'khala'],
  'uncle': ['chacha', 'mama ji', 'mamu', 'khalu'],
};
// dart format on

/// [relation] normalised, with its usual words.
Set<String> relationForms(String relation) {
  final key = normalize(relation);
  if (key.isEmpty) return const {};
  final forms = {key};
  for (final e in relationWords.entries) {
    if (e.key == key || e.value.contains(key)) {
      forms
        ..add(e.key)
        ..addAll(e.value);
    }
  }
  return forms;
}

/// The switched-on connections [text] names.
List<Connection> mentionedIn(String text, Iterable<Connection> connections) => [
  for (final c in connections)
    if (c.enabled && c.namedIn(text)) c,
];

/// Months, which are written with a capital but never name anyone.
// dart format off
const _notNames = {
  'january', 'february', 'march', 'april', 'may', 'june', 'july', 'august',
  'september', 'october', 'november', 'december', 'ok', 'okay', 'pm', 'am',
};
// dart format on

/// Names in [input] worth remembering as connections: words written with a
/// capital that don't start the sentence ("Sameer" in "Call Sameer about
/// rent"), as written, without the words of [placeTitles] (a capitalised
/// project name isn't a person). Never a stop word, a task verb or a month.
List<String> namesIn(String input, {Iterable<String> placeTitles = const []}) {
  final taken = {for (final t in placeTitles) ...normalize(t).split(' ')}
    ..remove('');
  final names = <String>[];
  final words = input.trim().split(RegExp(r'\s+'));
  for (var i = 1; i < words.length; i++) {
    // A possessive "Sameer's" is still Sameer.
    final w = words[i]
        .replaceAll(RegExp(r"['’]s$"), '')
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (w.length < 3 || !RegExp('^[A-Z][a-z]').hasMatch(w)) continue;
    final n = normalize(w);
    if (stopWords.contains(n) ||
        taskVerbs.contains(n) ||
        _notNames.contains(n) ||
        taken.contains(n) ||
        names.any((x) => normalize(x) == n)) {
      continue;
    }
    names.add(w);
  }
  return names;
}
