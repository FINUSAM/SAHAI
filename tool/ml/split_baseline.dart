// Runs today's rule splitter over a cases file and writes its items, so the
// language models can be scored against the rules on the same cases (M11).
//
// dart run tool/ml/split_baseline.dart <cases.jsonl> <predictions.jsonl>
import 'dart:convert';
import 'dart:io';

import 'package:sahai/engine/suggest/splitter.dart';

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: split_baseline.dart <cases.jsonl> <out.jsonl>');
    exit(64);
  }
  final out = StringBuffer();
  for (final line in File(args[0]).readAsLinesSync()) {
    if (line.trim().isEmpty) continue;
    final text = (jsonDecode(line) as Map<String, dynamic>)['text'] as String;
    out.writeln(jsonEncode({'items': splitCapture(text)}));
  }
  File(args[1]).writeAsStringSync(out.toString());
}
