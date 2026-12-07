import 'dart:math';

import 'text.dart';

/// A weighted bag of features (TF-IDF): rare words count for more than
/// common ones, so "Aslam" says more about where an item goes than "email".
typedef Vector = Map<String, double>;

/// Inverse document frequencies over a set of documents, each a list of
/// features. Unknown features get the highest weight, as if seen once.
class Idf {
  Idf(Iterable<List<String>> documents) {
    var count = 0;
    final seen = <String, int>{};
    for (final doc in documents) {
      count++;
      for (final f in doc.toSet()) {
        seen[f] = (seen[f] ?? 0) + 1;
      }
    }
    _docs = count;
    _weights = {
      for (final e in seen.entries) e.key: log((1 + count) / (1 + e.value)) + 1,
    };
  }

  late final int _docs;
  late final Map<String, double> _weights;

  /// Whether [feature] appears in any document.
  bool knows(String feature) => _weights.containsKey(feature);

  double weight(String feature) =>
      _weights[feature] ?? log((1 + _docs) / 1) + 1;

  /// The TF-IDF vector of [features], scaled to length 1.
  Vector vector(Iterable<String> features) {
    final counts = <String, double>{};
    for (final f in features) {
      counts[f] = (counts[f] ?? 0) + 1;
    }
    final v = {
      for (final e in counts.entries)
        e.key: e.value * weight(e.key) * _emphasis(e.key),
    };
    return unit(v);
  }
}

/// Word pairs and task verbs count half: a pair repeats its words, and a
/// verb says what to do more than where it belongs.
double _emphasis(String feature) =>
    feature.contains('_') || taskVerbs.contains(feature) ? 0.5 : 1;

/// [v] scaled to length 1 (empty stays empty).
Vector unit(Vector v) {
  final length = sqrt(v.values.fold<double>(0, (s, x) => s + x * x));
  if (length == 0) return const {};
  return {for (final e in v.entries) e.key: e.value / length};
}

/// The cosine of two unit vectors: 0 (nothing shared) to 1 (the same).
double cosine(Vector a, Vector b) {
  if (a.length > b.length) return cosine(b, a);
  var sum = 0.0;
  for (final e in a.entries) {
    final other = b[e.key];
    if (other != null) sum += e.value * other;
  }
  return sum;
}

/// How alike two titles are, 0 to 1, for duplicates and near-identical
/// names: shared words, or for short names the spelling (edit distance),
/// whichever is higher. "Website launch" and "website launch!" score 1.
double fuzzyTitleMatch(String a, String b) {
  final na = normalize(a);
  final nb = normalize(b);
  if (na.isEmpty || nb.isEmpty) return 0;
  if (na == nb) return 1;
  final ta = tokens(a).toSet();
  final tb = tokens(b).toSet();
  final words = ta.isEmpty || tb.isEmpty
      ? 0.0
      : ta.intersection(tb).length / ta.union(tb).length;
  final longest = max(na.length, nb.length);
  final spelling = longest > 24 ? 0.0 : 1 - editDistance(na, nb) / longest;
  return max(words, spelling);
}

/// How many single-letter changes turn [a] into [b] (Levenshtein).
int editDistance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      current[j] = min(
        min(current[j - 1] + 1, previous[j] + 1),
        previous[j - 1] + cost,
      );
    }
    previous = current;
  }
  return previous[b.length];
}

/// A common area of life, offered when the tree has nothing that fits
/// (M9 cold start). It exists only as a hint until the user accepts it.
class StarterDomain {
  const StarterDomain(this.name, {required this.synonyms, required this.words});

  final String name;

  /// Other names people give it. An existing domain with one of these names
  /// is used instead of making this one (Office â‰ˆ Work).
  final Set<String> synonyms;

  /// Words in a capture that point here, already stemmed.
  final Set<String> words;

  /// Whether a domain called [title] is this one under another name.
  bool namedBy(String title) {
    final name = normalize(title);
    return name == normalize(this.name) ||
        synonyms.any((s) => normalize(s) == name);
  }

  /// How many of [features] point here.
  int hits(Iterable<String> features) =>
      features.where((f) => words.contains(f)).length;
}

/// The starter domains (owner's list, M9 plan).
// dart format off
final starterDomains = [
  StarterDomain(
    'Work',
    synonyms: {'office', 'job', 'business', 'career', 'company', 'day job'},
    words: _stems({
      'work', 'office', 'job', 'client', 'clients', 'customer', 'meeting',
      'boss', 'manager', 'colleague', 'team', 'report', 'presentation',
      'deadline', 'designer', 'website', 'launch', 'proposal', 'contract',
      'code', 'bug', 'deploy', 'release', 'sprint', 'standup', 'slides',
      'interview', 'hiring', 'invoice', 'quarterly', 'review', 'demo',
      'stakeholder', 'roadmap', 'campaign', 'marketing', 'sales', 'product',
    }),
  ),
  StarterDomain(
    'Personal',
    synonyms: {'me', 'self', 'life', 'private', 'myself'},
    words: _stems({
      'personal', 'hobby', 'course', 'haircut', 'passport', 'licence',
      'license', 'car', 'service', 'phone', 'laptop', 'guitar', 'novel',
      'journal', 'holiday', 'trip', 'travel', 'flight', 'hotel', 'friend',
      'friends', 'party', 'clothes', 'shoes', 'gift', 'photos', 'blog',
    }),
  ),
  StarterDomain(
    'Family',
    synonyms: {'home', 'household', 'kids', 'family life'},
    words: _stems({
      'family', 'mom', 'mum', 'mother', 'dad', 'father', 'wife', 'husband',
      'kid', 'kids', 'son', 'daughter', 'parents', 'brother', 'sister',
      'school', 'birthday', 'grandma', 'grandpa', 'baby', 'nanny', 'homework',
      'groceries', 'grocery', 'dinner', 'anniversary', 'house', 'home',
      'plumber', 'electrician',
    }),
  ),
  StarterDomain(
    'Health',
    synonyms: {'fitness', 'wellbeing', 'wellness', 'medical', 'body'},
    words: _stems({
      'health', 'doctor', 'dentist', 'gym', 'workout', 'exercise', 'run',
      'running', 'medicine', 'medicines', 'pharmacy', 'prescription',
      'therapy', 'therapist', 'yoga', 'diet', 'hospital', 'checkup', 'blood',
      'fitness', 'sleep', 'vitamins', 'physio', 'eye', 'glasses', 'clinic',
      'meditate', 'meditation', 'swim', 'swimming', 'steps',
    }),
  ),
  StarterDomain(
    'Money',
    synonyms: {'finance', 'finances', 'bills', 'banking', 'financial'},
    words: _stems({
      'money', 'finance', 'bank', 'bill', 'bills', 'card', 'credit', 'pay',
      'tax', 'taxes', 'insurance', 'loan', 'rent', 'salary', 'budget', 'emi',
      'investment', 'invest', 'savings', 'account', 'transfer', 'mortgage',
      'premium', 'refund', 'expenses', 'receipt', 'stocks', 'mutual', 'fund',
      'pension', 'electricity', 'utility',
    }),
  ),
];
// dart format on

Set<String> _stems(Set<String> words) => {for (final w in words) stem(w)};
