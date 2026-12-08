import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../actions/capture_actions.dart';
import '../../actions/suggest_actions.dart';
import '../../app/providers.dart';
import '../../engine/node_type.dart';
import '../../engine/suggest/learner.dart';
import '../../engine/suggest/model.dart';
import '../../engine/suggest/placer.dart';
import '../../engine/suggest/similarity.dart';
import '../../engine/suggest/splitter.dart';
import '../../engine/suggest/text.dart';
import '../../engine/tree.dart';
import '../../shared/dashed_box.dart';
import '../../shared/strings.dart';
import '../explorer/action_feedback.dart';

/// Under each capture, one card per piece still waiting (M9, AT-134): Sahai's
/// guess at the domain, the project or stream and the parent task, each a
/// chip the user can change. Accepting files the item and teaches Sahai.
class CaptureSuggestions extends ConsumerStatefulWidget {
  const CaptureSuggestions({super.key, required this.entry});

  final CaptureEntry entry;

  @override
  ConsumerState<CaptureSuggestions> createState() => _CaptureSuggestionsState();
}

/// What the user has changed on one card. Until they change something, the
/// card follows the model, so a domain another card just made is reused.
class _Draft {
  _Draft(String title) : title = TextEditingController(text: title);

  final TextEditingController title;

  /// What Sahai suggested when the user first changed the card, kept so the
  /// correction compares like with like.
  Suggestion? frozen;
  List<PathStep>? path;
  var keepDuplicate = false;

  bool get edited => frozen != null;
}

class _CaptureSuggestionsState extends ConsumerState<CaptureSuggestions> {
  final _drafts = <String, _Draft>{};
  var _busy = false;

  @override
  void dispose() {
    for (final d in _drafts.values) {
      d.title.dispose();
    }
    super.dispose();
  }

  _Draft _draftFor(String input, Suggestion fresh) =>
      _drafts.putIfAbsent(normalize(input), () => _Draft(fresh.title));

  void _edit(_Draft draft, Suggestion fresh, List<PathStep> path) =>
      setState(() {
        draft.frozen ??= fresh;
        draft.path = path;
      });

  /// What filing [input] would send: the suggestion and the user's changes.
  ({Suggestion suggested, List<PathStep> path, String title}) _choice(
    String input,
    Suggestion fresh,
  ) {
    final draft = _draftFor(input, fresh);
    final suggested = draft.frozen ?? fresh;
    return (
      suggested: suggested,
      path: draft.path ?? fresh.path,
      title: draft.title.text,
    );
  }

  Future<void> _accept(String input, Suggestion fresh) async {
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(suggestActionsProvider);
    final choice = _choice(input, fresh);
    setState(() => _busy = true);
    final id = await runAction(
      context,
      () => actions.apply(
        suggested: choice.suggested,
        finalPath: choice.path,
        finalTitle: choice.title,
        captureId: widget.entry.id,
      ),
    );
    if (mounted) setState(() => _busy = false);
    if (id == null) return;
    _forget(input);
    showUndo(
      messenger,
      Strings.filedIn(_label(choice.path)),
      () => actions.undo(id),
    );
  }

  Future<void> _dismiss(
    String input,
    Suggestion fresh, {
    CorrectionOutcome outcome = CorrectionOutcome.dismissed,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(suggestActionsProvider);
    final suggested = _drafts[normalize(input)]?.frozen ?? fresh;
    final id = await runAction(
      context,
      () => actions.dismiss(
        suggested: suggested,
        captureId: widget.entry.id,
        outcome: outcome,
      ),
    );
    if (id == null) return;
    _forget(input);
    showUndo(
      messenger,
      outcome == CorrectionOutcome.duplicate
          ? Strings.skippedDuplicate
          : Strings.suggestionDismissed,
      () => actions.undo(id),
    );
  }

  /// Files every card in order. A card the user hasn't touched is placed
  /// again just before it's filed, so one new "Work" serves them all.
  Future<void> _acceptAll(List<String> inputs) async {
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(suggestActionsProvider);
    setState(() => _busy = true);
    final ids = <String>[];
    var last = '';
    for (final input in inputs) {
      final draft = _drafts[normalize(input)];
      final fresh = place(input, await actions.loadModel());
      final choice = draft != null && draft.edited
          ? _choice(input, fresh)
          : (
              suggested: fresh,
              path: fresh.path,
              title: draft?.title.text ?? fresh.title,
            );
      if (!mounted) return;
      final id = await runAction(
        context,
        () => actions.apply(
          suggested: choice.suggested,
          finalPath: choice.path,
          finalTitle: choice.title,
          captureId: widget.entry.id,
        ),
      );
      if (id == null) break;
      ids.add(id);
      last = _label(choice.path);
      _forget(input);
    }
    if (mounted) setState(() => _busy = false);
    if (ids.isEmpty) return;
    showUndo(
      messenger,
      ids.length == 1 ? Strings.filedIn(last) : Strings.filedCount(ids.length),
      () async {
        for (final id in ids.reversed) {
          await actions.undo(id);
        }
      },
    );
  }

  void _forget(String input) {
    final draft = _drafts.remove(normalize(input));
    if (draft == null) return;
    // The card may still be on screen for a frame while the list updates.
    WidgetsBinding.instance.addPostFrameCallback((_) => draft.title.dispose());
  }

  Future<void> _rename(_Draft draft, Suggestion fresh) async {
    final name = await askName(
      context,
      title: Strings.renameItem,
      initial: draft.title.text,
    );
    if (name == null || name == draft.title.text) return;
    setState(() {
      draft.frozen ??= fresh;
      draft.path ??= fresh.path;
      draft.title.text = name;
    });
  }

  /// "Join with the one above" (E-028), with Undo.
  Future<void> _join(Piece before, Piece piece) async {
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(suggestActionsProvider);
    final lesson = await runAction(
      context,
      () => actions.joinPieces(before, piece),
    );
    if (lesson == null) return;
    showUndo(messenger, Strings.joined, () => actions.undoSplitLesson(lesson));
  }

  /// "Split into two" (E-028): the user taps the word the second item
  /// starts with.
  Future<void> _split(String input) async {
    final at = await showDialog<int>(
      context: context,
      builder: (_) => SplitDialog(words: displayWords(input)),
    );
    if (at == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(suggestActionsProvider);
    final lesson = await runAction(
      context,
      () => actions.splitPiece(input, at),
    );
    if (lesson == null) return;
    showUndo(
      messenger,
      Strings.splitDone,
      () => actions.undoSplitLesson(lesson),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = ref.watch(suggestModelProvider).value;
    final handled = ref.watch(handledInputsProvider).value;
    final rules = ref.watch(captureRulesProvider).value;
    if (model == null || handled == null || rules == null) {
      return const SizedBox.shrink();
    }
    final pending = SuggestActions.pendingPieces(
      widget.entry.text,
      handled[widget.entry.id] ?? const {},
      rules: SuggestActions.splitRulesOf(rules),
    );
    if (pending.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final onePiece = pending.length == 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A heading only when there's more than one card to accept.
          if (pending.length > 1)
            Row(
              children: [
                Expanded(
                  child: Text(
                    Strings.sahaiSuggests,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () =>
                            _acceptAll([for (final p in pending) p.piece.text]),
                  child: const Text(Strings.acceptAll),
                ),
              ],
            ),
          for (final p in pending)
            _card(
              p.piece.text,
              model,
              onePiece: onePiece,
              joinTo: p.joinTo,
              piece: p.piece,
            ),
        ],
      ),
    );
  }

  Widget _card(
    String input,
    SuggestModel model, {
    required bool onePiece,
    required Piece piece,
    Piece? joinTo,
  }) {
    final fresh = place(input, model);
    final draft = _draftFor(input, fresh);
    final showTitle =
        !onePiece ||
        normalize(draft.title.text) != normalize(widget.entry.text);
    final path = draft.path ?? fresh.path;
    final tree = model.tree;
    final domain = path[0];
    final container = path[1];
    final parent = path.length > 2 ? path[2] : null;
    final containerId = container.nodeId;
    final showParent =
        parent != null ||
        (container.type == NodeType.project &&
            containerId != null &&
            _openTasks(tree, containerId).isNotEmpty);
    // The places of the people the text names come first in the pickers
    // (E-024), with the domains and projects that hold them.
    final theirs = <String>{
      for (final c in model.connectionsIn(input))
        for (final id in c.liveNodeIds(tree)) ...[
          id,
          for (final a in tree.ancestorsOf(id)) a.id,
        ],
    };
    return SuggestionCard(
      key: ValueKey('${widget.entry.id}/${normalize(input)}'),
      title: draft.title.text,
      showTitle: showTitle,
      domain: domain,
      container: container,
      showParent: showParent,
      parent: parent,
      duplicate: !draft.edited && !draft.keepDuplicate ? fresh.duplicate : null,
      because: !draft.edited && fresh.connectionNames.isNotEmpty
          ? Strings.becauseOf(fresh.connectionNames)
          : null,
      busy: _busy,
      onJoin: joinTo == null ? null : () => _join(joinTo, piece),
      onSplit: displayWords(input).length < 2 ? null : () => _split(input),
      onDomain: () async {
        final picked = await pickLevel(
          context,
          level: Strings.domainLevel,
          current: domain,
          options: domainOptions(tree, first: theirs),
          newTypes: const [NodeType.domain],
        );
        if (picked?.step case final step?) {
          if (step.sameAs(domain)) return;
          _edit(draft, fresh, place(input, model, domain: step).path);
        }
      },
      onContainer: () async {
        final picked = await pickLevel(
          context,
          level: Strings.typeName(container.type),
          current: container,
          options: containerOptions(
            tree,
            domain,
            current: container,
            first: theirs,
          ),
          newTypes: const [NodeType.project, NodeType.stream],
        );
        if (picked?.step case final step?) {
          if (step.sameAs(container)) return;
          _edit(draft, fresh, [domain, step]);
        }
      },
      onParent: () async {
        final picked = await pickLevel(
          context,
          level: Strings.parentLevel,
          current: parent,
          options: [
            if (containerId != null)
              for (final t in _openTasks(tree, containerId))
                PathStep(type: t.type, nodeId: t.id, title: t.title),
          ],
          allowNone: true,
        );
        if (picked == null) return;
        final step = picked.step;
        if (step == null
            ? parent == null
            : parent != null && step.sameAs(parent)) {
          return;
        }
        _edit(draft, fresh, [domain, container, ?step]);
      },
      onRename: () => _rename(draft, fresh),
      onSkipDuplicate: () =>
          _dismiss(input, fresh, outcome: CorrectionOutcome.duplicate),
      onKeepDuplicate: () => setState(() => draft.keepDuplicate = true),
      onDismiss: () => _dismiss(input, fresh),
      onAccept: () => _accept(input, fresh),
    );
  }
}

String _label(List<PathStep> path) =>
    path.map((p) => p.title).join(Strings.pathSeparator);

List<TreeNode> _openTasks(Tree tree, String projectId) => [
  for (final t in tree.childrenOf(projectId))
    if (t.type == NodeType.task && t.isTodo) t,
];

/// The domains there are, then the starter domains not yet made (M9 cold
/// start), each new until accepted. Domains in [first] come first.
List<PathStep> domainOptions(Tree tree, {Set<String> first = const {}}) => [
  for (final d in _firstThen(tree.roots, first))
    PathStep(type: NodeType.domain, nodeId: d.id, title: d.title),
  for (final s in starterDomains)
    if (!tree.roots.any((d) => s.namedBy(d.title)))
      PathStep(type: NodeType.domain, title: s.name),
];

/// The open projects and the streams in [domain], with [current] kept when
/// it's a new one. Those in [first] come first.
List<PathStep> containerOptions(
  Tree tree,
  PathStep domain, {
  PathStep? current,
  Set<String> first = const {},
}) => [
  if (current != null && current.isNew) current,
  if (domain.nodeId case final id?)
    for (final c in _firstThen(tree.childrenOf(id), first))
      if (c.type != NodeType.task && SuggestModel.isCandidate(c))
        PathStep(type: c.type, nodeId: c.id, title: c.title),
];

/// [nodes] with those in [first] moved ahead, otherwise in order.
List<TreeNode> _firstThen(List<TreeNode> nodes, Set<String> first) => [
  for (final n in nodes)
    if (first.contains(n.id)) n,
  for (final n in nodes)
    if (!first.contains(n.id)) n,
];

/// One suggestion: its title, a chip per level and what to do with it.
class SuggestionCard extends StatelessWidget {
  const SuggestionCard({
    super.key,
    required this.title,
    required this.showTitle,
    required this.domain,
    required this.container,
    required this.showParent,
    required this.parent,
    required this.duplicate,
    this.because,
    required this.busy,
    this.onJoin,
    this.onSplit,
    required this.onDomain,
    required this.onContainer,
    required this.onParent,
    required this.onRename,
    required this.onSkipDuplicate,
    required this.onKeepDuplicate,
    required this.onDismiss,
    required this.onAccept,
  });

  final String title;

  /// Off when the card is the capture's only piece and says the same.
  final bool showTitle;
  final PathStep domain;
  final PathStep container;

  /// Whether a parent chip shows: in a project with open tasks.
  final bool showParent;

  /// The parent task, or null for none.
  final PathStep? parent;
  final DuplicateHint? duplicate;

  /// "Because of Sameer" when a connection steered it (E-024).
  final String? because;
  final bool busy;

  /// "Join with the one above", when there is one to join (E-028).
  final VoidCallback? onJoin;

  /// "Split into two", when there are words to split.
  final VoidCallback? onSplit;
  final VoidCallback onDomain;
  final VoidCallback onContainer;
  final VoidCallback onParent;
  final VoidCallback onRename;
  final VoidCallback onSkipDuplicate;
  final VoidCallback onKeepDuplicate;
  final VoidCallback onDismiss;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showTitle) ...[
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                  semanticLabel: Strings.sahaiSuggests,
                ),
                LevelChip(
                  level: Strings.domainLevel,
                  step: domain,
                  onTap: onDomain,
                ),
                LevelChip(
                  level: Strings.typeName(container.type),
                  step: container,
                  onTap: onContainer,
                ),
                if (showParent)
                  LevelChip(
                    level: Strings.parentLevel,
                    step: parent,
                    onTap: onParent,
                  ),
              ],
            ),
            if (because case final reason?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.person_outline,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        reason,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (duplicate case final dup?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.content_copy_outlined,
                      size: 18,
                      color: theme.colorScheme.tertiary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(Strings.similarTo(dup.title))),
                    TextButton(
                      onPressed: busy ? null : onSkipDuplicate,
                      child: const Text(Strings.skipDuplicate),
                    ),
                  ],
                ),
              ),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (onJoin != null || onSplit != null)
                  PopupMenuButton<VoidCallback>(
                    enabled: !busy,
                    tooltip: Strings.moreFor(title),
                    icon: const Icon(Icons.more_horiz),
                    onSelected: (run) => run(),
                    itemBuilder: (_) => [
                      if (onJoin case final join?)
                        PopupMenuItem(
                          value: join,
                          child: const Text(Strings.joinAbove),
                        ),
                      if (onSplit case final split?)
                        PopupMenuItem(
                          value: split,
                          child: const Text(Strings.splitHere),
                        ),
                    ],
                  ),
                TextButton(
                  onPressed: busy ? null : onRename,
                  child: const Text(Strings.rename),
                ),
                TextButton(
                  onPressed: busy ? null : onDismiss,
                  child: Text(
                    Strings.dismiss,
                    semanticsLabel: Strings.dismissLabel(title),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: busy ? null : onAccept,
                  child: Text(
                    Strings.accept,
                    semanticsLabel: Strings.acceptLabel(title),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One level of the place: solid when it exists, dashed with "New" when
/// Sahai would make it (M9).
class LevelChip extends StatelessWidget {
  const LevelChip({
    super.key,
    required this.level,
    required this.step,
    required this.onTap,
  });

  final String level;

  /// Null for "no parent task".
  final PathStep? step;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isNew = step?.isNew ?? false;
    final title = step?.title ?? Strings.noParent;
    const radius = BorderRadius.all(Radius.circular(12));
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$level  ',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    TextSpan(text: title, style: theme.textTheme.labelLarge),
                  ],
                ),
              ),
            ),
            if (isNew) ...[
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: const BorderRadius.all(Radius.circular(6)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    Strings.newBadge,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_down, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      label: Strings.levelChip(level, title, isNew: isNew),
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: isNew
                ? DashedBox(color: scheme.primary, child: content)
                : DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: scheme.outline),
                      borderRadius: radius,
                    ),
                    child: content,
                  ),
          ),
        ),
      ),
    );
  }
}

/// A level picked in [pickLevel]: a step, or none (only for the parent).
typedef LevelPick = ({PathStep? step});

/// The choices for one level, then "New …" for each of [newTypes], which
/// asks for a name. Null when closed without a choice.
Future<LevelPick?> pickLevel(
  BuildContext context, {
  required String level,
  required PathStep? current,
  required List<PathStep> options,
  List<NodeType> newTypes = const [],
  bool allowNone = false,
}) => showModalBottomSheet<LevelPick>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (sheet) {
    final theme = Theme.of(sheet);
    bool chosen(PathStep? s) =>
        current == null ? s == null : s != null && s.sameAs(current);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * 0.85,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                Strings.chooseLevel(level),
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (allowNone)
              ListTile(
                leading: _Tick(on: chosen(null)),
                title: const Text(Strings.noParent),
                subtitle: const Text(Strings.noParentHint),
                onTap: () => Navigator.of(sheet).pop((step: null)),
              ),
            for (final option in options)
              ListTile(
                leading: _Tick(on: chosen(option)),
                title: Text(option.title),
                subtitle: option.isNew ? const Text(Strings.newHint) : null,
                onTap: () => Navigator.of(sheet).pop((step: option)),
              ),
            for (final type in newTypes)
              ListTile(
                leading: const Icon(Icons.add),
                title: Text(Strings.newLevel(type)),
                onTap: () async {
                  final name = await askName(
                    sheet,
                    title: Strings.nameNew(type),
                  );
                  if (name != null && sheet.mounted) {
                    Navigator.of(sheet)
                        .pop((step: PathStep(type: type, title: name)));
                  }
                },
              ),
          ],
        ),
      ),
    );
  },
);

class _Tick extends StatelessWidget {
  const _Tick({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) => Icon(
    on ? Icons.check : null,
    color: Theme.of(context).colorScheme.primary,
    semanticLabel: on ? Strings.selected : null,
  );
}

/// Asks for a name; null when cancelled or left empty.
Future<String?> askName(
  BuildContext context, {
  required String title,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (context) => _NameDialog(title: title, initial: initial),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    Navigator.of(context).pop(name.isEmpty ? null : name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _name,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: Strings.itemTitle),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(Strings.cancel),
      ),
      ValueListenableBuilder(
        valueListenable: _name,
        builder: (context, value, _) => FilledButton(
          onPressed: value.text.trim().isEmpty ? null : _done,
          child: const Text(Strings.ok),
        ),
      ),
    ],
  );
}

/// The words of a card, to tap the one the second item starts with
/// (E-028). Pops the word's index.
class SplitDialog extends StatefulWidget {
  const SplitDialog({super.key, required this.words});

  final List<String> words;

  @override
  State<SplitDialog> createState() => _SplitDialogState();
}

class _SplitDialogState extends State<SplitDialog> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final words = widget.words;
    return AlertDialog(
      title: const Text(Strings.splitTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(Strings.splitHint),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < words.length; i++)
                  ChoiceChip(
                    label: Text(words[i]),
                    selected: _at != null && i >= _at!,
                    showCheckmark: i == _at,
                    // The first word can't start a second item.
                    onSelected: i == 0 ? null : (_) => setState(() => _at = i),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(Strings.cancel),
        ),
        FilledButton(
          onPressed: _at == null ? null : () => Navigator.of(context).pop(_at),
          child: const Text(Strings.split),
        ),
      ],
    );
  }
}
