import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../actions/capture_actions.dart';
import '../../app/home_shell.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/speech_input.dart';
import '../../engine/node_type.dart';
import '../../engine/speech/speech_fixes.dart';
import '../../engine/tree.dart';
import '../../shared/strings.dart';
import '../../shared/time_format.dart';
import '../explorer/action_feedback.dart';
import 'suggestion_cards.dart';

/// The Capture tab (PRD 8.5, M6 frames 1 to 7): a box to capture a thought
/// without leaving the tab, and the captures, newest first.
class CaptureScreen extends ConsumerWidget {
  const CaptureScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final captures = ref.watch(capturesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.capture),
        actions: const [SettingsButton()],
      ),
      body: Column(
        children: [
          const _CaptureBox(),
          Expanded(
            child: switch (captures) {
              AsyncData(:final value) when value.isEmpty => const _Empty(),
              AsyncData(:final value) => ListView.separated(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: value.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CaptureRow(entry: value[i]),
                    CaptureSuggestions(
                      key: ValueKey(value[i].id),
                      entry: value[i],
                    ),
                  ],
                ),
              ),
              AsyncError() => const Center(child: Text(Strings.loadError)),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ],
      ),
    );
  }
}

/// Grows to about 6 lines, then scrolls. Enter starts a new line and only
/// Save saves, so a capture can be a whole list (M6 decision 6).
///
/// Where the phone has an on-device speech recogniser, a microphone fills
/// the box by voice (M10, E-026): Sahai's speech fixes are made as the
/// words arrive, with Undo, and fixing what was heard before Save teaches
/// new ones, with Undo.
class _CaptureBox extends ConsumerStatefulWidget {
  const _CaptureBox();

  @override
  ConsumerState<_CaptureBox> createState() => _CaptureBoxState();
}

class _CaptureBoxState extends ConsumerState<_CaptureBox> {
  final _text = TextEditingController();
  var _saving = false;

  StreamSubscription<SpeechEvent>? _speech;

  /// The recogniser in use, kept so dispose can stop it without `ref`.
  SpeechInput? _input;
  var _listening = false;

  /// The box's text before listening started, kept ahead of the words.
  var _before = '';

  /// The box's text right after the last words arrived, to learn from what
  /// the user changes before Save.
  String? _dictated;

  @override
  void dispose() {
    _speech?.cancel();
    if (_listening) _input?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _show(String words) {
    final text = [
      if (_before.trim().isNotEmpty) _before.trimRight(),
      if (words.isNotEmpty) words,
    ].join(' ');
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _toggleListening() async {
    final SpeechInput speech = _input ?? ref.read(speechInputProvider);
    _input = speech;
    if (_listening) {
      await speech.stop();
      return;
    }
    _before = _text.text;
    _speech ??= speech.events.listen(_onSpeech);
    setState(() => _listening = true);
    final started = await speech.start(hints: _hints());
    if (!mounted) return;
    if (!started) {
      setState(() => _listening = false);
      showMessage(context, Strings.micRefused);
    }
  }

  /// Names Sahai knows, so the recogniser expects them: people, places and
  /// what speech fixes write.
  List<String> _hints() {
    final tree = ref.read(treeProvider).value;
    return <String>{
      for (final c in ref.read(connectionsProvider).value ?? const [])
        if (c.enabled) ...[c.name, ...c.otherNames],
      if (tree != null)
        for (final n in tree.nodes)
          if (_isPlace(n)) n.title,
      for (final f in ref.read(speechFixesProvider).value ?? const [])
        if (f.enabled) f.meant,
    }.toList();
  }

  static bool _isPlace(TreeNode n) => const {
    NodeType.domain,
    NodeType.project,
    NodeType.stream,
  }.contains(n.type);

  void _onSpeech(SpeechEvent event) {
    if (!mounted) return;
    switch (event) {
      case SpeechReady():
        break;
      case SpeechPartial(:final text):
        _show(text);
      case SpeechFinal(:final text):
        setState(() => _listening = false);
        _heard(text);
      case SpeechFailed(:final reason):
        setState(() => _listening = false);
        _show('');
        showMessage(context, switch (reason) {
          SpeechFailure.noMatch => Strings.noSpeechHeard,
          SpeechFailure.permission => Strings.micRefused,
          SpeechFailure.language => Strings.speechLanguageMissing,
          SpeechFailure.other => Strings.speechStopped,
        });
    }
  }

  /// The final words, with the speech fixes made and an Undo for them.
  void _heard(String words) {
    final fixes = ref.read(speechFixesProvider).value ?? const <SpeechFix>[];
    final fixed = applyFixes(words, fixes);
    _show(fixed.text);
    _dictated = _text.text;
    if (fixed.applied.isEmpty) return;
    final withFixes = _text.text;
    showUndo(
      ScaffoldMessenger.of(context),
      Strings.speechFixed([
        for (final f in fixed.applied)
          Strings.fixPair(f.original, f.replacement),
      ]),
      () async {
        // Only while the box still says what the fixes made.
        if (!mounted || _text.text != withFixes) return;
        _show(words);
        _dictated = _text.text;
      },
    );
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final suggest = ref.read(suggestActionsProvider);
    final fixes = ref.read(speechFixActionsProvider);
    final dictated = _dictated;
    final saved = _text.text;
    setState(() => _saving = true);
    final id = await runAction(
      context,
      () => ref.read(captureActionsProvider).add(_text.text),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (id == null) return;
    _text.clear();
    _dictated = null;
    // What the user changed in dictated words teaches speech fixes (E-026).
    final learned = dictated == null
        ? const <SpeechFix>[]
        : await fixes.learn(dictated, saved);
    // Where Sahai is trusted, it files on its own, with Undo (M9, E-022).
    final filed = await suggest.autoFile(id);
    if (filed.isEmpty) {
      if (learned.isNotEmpty) {
        showUndo(
          messenger,
          Strings.speechLearned([
            for (final f in learned) Strings.fixPair(f.heard, f.meant),
          ]),
          () => fixes.forgetLearned([for (final f in learned) f.id]),
        );
      }
      return;
    }
    showUndo(
      messenger,
      filed.length == 1
          ? Strings.filedIn(filed.single.label)
          : Strings.filedCount(filed.length),
      () async {
        for (final f in filed.reversed) {
          await suggest.undo(f.correctionId);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSpeak = ref.watch(speechAvailableProvider).value ?? false;
    if (canSpeak) {
      // Kept loaded, so the fixes and hints are ready when words arrive.
      ref.watch(speechFixesProvider);
      ref.watch(connectionsProvider);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              minLines: 1,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: _listening ? Strings.listening : Strings.captureHint,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          if (canSpeak) ...[
            const SizedBox(width: 4),
            SizedBox(
              height: 56,
              child: IconButton(
                isSelected: _listening,
                icon: const Icon(Icons.mic_none),
                selectedIcon: const Icon(Icons.stop_circle_outlined),
                tooltip: _listening ? Strings.stopListening : Strings.speak,
                onPressed: _saving ? null : _toggleListening,
              ),
            ),
          ],
          const SizedBox(width: 12),
          ValueListenableBuilder(
            valueListenable: _text,
            builder: (context, value, _) => SizedBox(
              height: 56,
              child: FilledButton(
                onPressed: value.text.trim().isEmpty || _saving ? null : _save,
                child: const Text(Strings.save),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(Strings.nothingCaptured, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              Strings.nothingCapturedBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Sun, Nov 15 · 6:00 PM", plus "· 3 items made" once some are (frame 11).
String captureLine(CaptureEntry entry) => [
  capturedTime(entry.capturedAt),
  if (entry.itemsMade > 0) Strings.itemsMade(entry.itemsMade),
].join(Strings.separator);

/// The first 3 lines, its time, a Create button and a menu (frame 2).
class _CaptureRow extends StatelessWidget {
  const _CaptureRow({required this.entry});

  final CaptureEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Only the text opens the menu, so TalkBack reaches Create and the menu
    // button on their own rather than as one merged row.
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => showCaptureMenu(context, entry),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    captureLine(entry),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        OutlinedButton(
          onPressed: () => context.push(Routes.createFromCapture(entry.id)),
          child: const Text(
            Strings.create,
            semanticsLabel: Strings.createFromThis,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: IconButton(
            icon: const Icon(Icons.more_vert),
            tooltip: Strings.captureActions,
            onPressed: () => showCaptureMenu(context, entry),
          ),
        ),
      ],
    );
  }
}

/// The whole text, when it was captured, then Create an item, Edit and
/// Delete (frame 5).
Future<void> showCaptureMenu(BuildContext context, CaptureEntry entry) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) {
        final theme = Theme.of(sheet);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                    child: Text(entry.text, style: theme.textTheme.titleMedium),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      Strings.capturedOn(captureLine(entry)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.add),
                    title: const Text(Strings.createAnItem),
                    subtitle: const Text(Strings.createAnItemHint),
                    onTap: () {
                      Navigator.of(sheet).pop();
                      context.push(Routes.createFromCapture(entry.id));
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text(Strings.edit),
                    onTap: () {
                      Navigator.of(sheet).pop();
                      context.push(Routes.editCapture(entry.id));
                    },
                  ),
                  // The row's context, not the sheet's, which closes first.
                  Consumer(
                    builder: (_, ref, _) => ListTile(
                      leading: const Icon(Icons.delete_outline),
                      title: const Text(Strings.delete),
                      onTap: () {
                        Navigator.of(sheet).pop();
                        _delete(
                          context,
                          ref.read(captureActionsProvider),
                          entry,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

/// No "Are you sure?": Undo for 5 seconds, as elsewhere (frame 7, AT-098).
Future<void> _delete(
  BuildContext context,
  CaptureActions captures,
  CaptureEntry entry,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final done = await runAction(context, () async {
    await captures.delete(entry.id);
    return true;
  });
  if (done == null) return;
  showUndo(
    messenger,
    Strings.captureDeleted,
    () => captures.undoDelete(entry.id),
  );
}
