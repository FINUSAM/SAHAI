import 'text.dart';

/// Cuts a brain dump into separate items (M9, decision record 0011): one per
/// line, bullet or number, at ";", "and then" and "also", and at a comma or
/// "and" when the next words start a new to-do with a task verb ("Email the
/// designer, pay the card bill and book the dentist" makes three).
///
/// Rules, not a model: a capture the rules can't split stays one item, and
/// the user can still edit each card.
List<String> splitCapture(String capture) {
  final items = <String>[];
  for (final line in capture.split(RegExp(r'[\r\n]+'))) {
    final unbulleted = line.replaceFirst(
      RegExp(r'^\s*(?:[-*•·]+|\d+[.)])\s*'),
      '',
    );
    for (final part in unbulleted.split(
      RegExp(r';|\band then\b|(?<=[.!?])\s+(?=[A-Z])', caseSensitive: false),
    )) {
      items.addAll(_splitAtVerbs(part));
    }
  }
  return [
    for (final item in items)
      if (_tidy(item) case final clean when clean.isNotEmpty) clean,
  ];
}

/// Splits at ", ", " and " or " also " when the word after it is a task
/// verb, so "call mum and dad" stays one item but "call mum and pay rent"
/// becomes two.
List<String> _splitAtVerbs(String part) {
  final joints = RegExp(r',\s*(?:and\s+)?|\s+and\s+|\s+also\s+');
  final pieces = <String>[];
  var start = 0;
  for (final joint in joints.allMatches(part)) {
    final rest = part.substring(joint.end).trimLeft();
    final next = normalize(rest).split(' ').first;
    if (taskVerbs.contains(next)) {
      pieces.add(part.substring(start, joint.start));
      start = joint.end;
    }
  }
  pieces.add(part.substring(start));
  return pieces;
}

String _tidy(String item) {
  var clean = item.trim();
  clean = clean.replaceFirst(
    RegExp(r'^(?:and|also|then|plus)\s+', caseSensitive: false),
    '',
  );
  clean = clean.replaceFirst(RegExp(r'[\s.,;:!]+$'), '');
  return sentenceCase(clean);
}
