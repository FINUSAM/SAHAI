import 'package:flutter_test/flutter_test.dart';
import 'package:sahai/actions/capture_actions.dart';
import 'package:sahai/actions/node_actions.dart';
import 'package:sahai/actions/suggest_actions.dart';
import 'package:sahai/engine/suggest/model.dart';
import 'package:sahai/engine/suggest/placer.dart';
import 'package:sahai/engine/suggest/splitter.dart';

import '../helpers.dart';

/// Join and Split on suggestion cards: learned, undone, edited and
/// forgotten (M10, E-028).
void main() {
  late TestApp app;
  late SuggestActions suggest;

  setUp(() {
    app = TestApp();
    var n = 0;
    suggest = SuggestActions(
      app.db,
      app.actions,
      clock: app.clock.clock,
      newId: () => 'rule-${++n}',
    );
  });

  tearDown(() => app.close());

  Future<List<({Piece piece, Piece? joinTo})>> pieces(String text) async =>
      SuggestActions.pendingPieces(
        text,
        const {},
        rules: SuggestActions.splitRulesOf(await suggest.rules()),
      );

  Future<List<String>> pending(String text) async => [
    for (final p in await pieces(text)) p.piece.text,
  ];

  test('AT-151 "Join with the one above" keeps the two together, for this '
      'capture and the next like it; Undo splits them again', () async {
    const mom = 'Call mom. Also I need to tell her about dinner.';
    final cards = await pieces(mom);
    expect(cards.map((c) => c.piece.text), [
      'Call mom',
      'I need to tell her about dinner',
    ]);
    expect(cards.first.joinTo, isNull);
    final second = cards.last;
    expect(second.joinTo, isNotNull);

    final lesson = await suggest.joinPieces(second.joinTo!, second.piece);
    expect(await pending(mom), [
      'Call mom. Also I need to tell her about dinner',
    ]);
    expect(await pending('Call dad and tell him the plan'), [
      'Call dad and tell him the plan',
    ]);
    // Only that pair of lead words.
    expect(await pending('Call mom and pay rent'), ['Call mom', 'Pay rent']);

    final rule = (await suggest.rules()).single;
    expect(rule.kind, RuleKind.join);
    expect(rule.pattern, 'call tell');
    expect(rule.source, RuleSource.learned);

    await suggest.undoSplitLesson(lesson);
    expect(await pending(mom), hasLength(2));
    expect(await suggest.rules(), isEmpty);
  });

  test('pieces on separate lines, or already handled, are not offered to '
      'join', () async {
    final lines = await pieces('Call mom\ntell her about dinner');
    expect(lines.last.joinTo, isNull);
    final handled = SuggestActions.pendingPieces('Call mom and pay rent', {
      'call mom',
    });
    expect(handled.single.piece.text, 'Pay rent');
    expect(handled.single.joinTo, isNull);
  });

  test('AT-152 "Split into two" after a joint learns the word, so the next '
      'capture splits too; Undo takes it back', () async {
    const text = 'call mom and also i need to tell Priya about the deck';
    expect(await pending(text), hasLength(1));
    final input = (await pending(text)).single;
    final at = displayWords(input).indexOf('I');

    final lesson = await suggest.splitPiece(input, at);
    final rule = (await suggest.rules()).single;
    expect(rule.kind, RuleKind.split);
    expect(rule.pattern, 'tell');
    expect(await pending(text), [
      'Call mom',
      'I need to tell Priya about the deck',
    ]);
    expect(await pending('Book the hall, tell Aslam the date'), [
      'Book the hall',
      'Tell Aslam the date',
    ]);

    await suggest.undoSplitLesson(lesson);
    expect(await pending(text), hasLength(1));
  });

  test('a split with no joint before it cuts those exact words', () async {
    expect(await pending('call mom pay rent'), ['Call mom pay rent']);
    await suggest.splitPiece('Call mom pay rent', 2);
    expect((await suggest.rules()).single.pattern, 'call mom pay rent|2');
    expect(await pending('call mom pay rent'), ['Call mom', 'Pay rent']);
    // Other words are left alone.
    expect(await pending('call dad pay rent'), ['Call dad pay rent']);
  });

  test('the newest decision wins, and teaching an old rule again then '
      'undoing it leaves it as it was', () async {
    const text = 'Call mom and ask her about dinner';
    final first = await pieces(text);
    await suggest.joinPieces(first.last.joinTo!, first.last.piece);
    expect(await pending(text), hasLength(1));

    app.clock.advance(const Duration(minutes: 1));
    final split = await suggest.splitPiece(
      (await pending(text)).single,
      displayWords(text).indexOf('ask'),
    );
    expect(await pending(text), ['Call mom', 'Ask her about dinner']);

    await suggest.undoSplitLesson(split);
    expect(await pending(text), hasLength(1));

    // Joining again where a switched-off join rule exists turns it back on;
    // Undo switches it off again rather than deleting it.
    final join = (await suggest.rules()).single;
    await suggest.setRuleEnabled(join.id, enabled: false);
    final again = await pieces(text);
    final lesson = await suggest.joinPieces(
      again.last.joinTo!,
      again.last.piece,
    );
    expect(lesson.ruleId, join.id);
    expect((await suggest.rules()).single.enabled, isTrue);
    await suggest.undoSplitLesson(lesson);
    final after = (await suggest.rules()).single;
    expect(after.enabled, isFalse);
    expect(after.id, join.id);
  });

  test('editing makes a rule the user\'s own, so Forget keeps it; learned '
      'ones go', () async {
    final text = await pieces('Call mom and ask her about dinner');
    await suggest.joinPieces(text.last.joinTo!, text.last.piece);
    await suggest.splitPiece('Call mom pay rent', 2);
    final join = (await suggest.rules()).firstWhere(
      (r) => r.kind == RuleKind.join,
    );

    await suggest.editSplitRule(join.id, 'Call Tell');
    var rules = await suggest.rules();
    final edited = rules.firstWhere((r) => r.id == join.id);
    expect(edited.pattern, 'call tell');
    expect(edited.source, RuleSource.manual);

    await expectLater(
      suggest.editSplitRule(join.id, 'call'),
      throwsA(isA<ActionRejected>()),
    );

    await suggest.forgetLearning();
    rules = await suggest.rules();
    expect(rules.single.id, join.id);
  });

  test('a split must leave words on both sides', () async {
    await expectLater(
      suggest.splitPiece('Call mom', 0),
      throwsA(isA<ActionRejected>()),
    );
    await expectLater(
      suggest.splitPiece('Call mom', 2),
      throwsA(isA<ActionRejected>()),
    );
    expect(await suggest.rules(), isEmpty);
  });

  test('a joined capture is done once its one item is filed', () async {
    const body = 'Call mom. Tell her about dinner';
    final capture = await CaptureActions(
      app.db,
      clock: app.clock.clock,
    ).add(body);
    final cards = await pieces(body);
    await suggest.joinPieces(cards.last.joinTo!, cards.last.piece);
    final input = (await pending(body)).single;
    final s = place(input, await suggest.loadModel());
    await suggest.apply(
      suggested: s,
      finalPath: s.path,
      finalTitle: s.title,
      captureId: capture,
    );
    final live = await CaptureActions(
      app.db,
      clock: app.clock.clock,
    ).watch().first;
    expect(live.where((c) => c.id == capture), isEmpty);
  });
}
