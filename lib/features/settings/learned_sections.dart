import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../engine/node_type.dart';
import '../../engine/speech/speech_fixes.dart';
import '../../engine/suggest/connections.dart';
import '../../engine/suggest/learner.dart';
import '../../engine/suggest/model.dart';
import '../../engine/tree.dart';
import '../../shared/strings.dart';
import '../capture/place_picker_screen.dart';
import '../explorer/action_feedback.dart';
import '../explorer/explorer_rows.dart';
import 'setting_widgets.dart';

/// The parts of What Sahai has learned added in M10: people and their
/// places (E-024), how captures are split (E-028) and speech fixes (E-025).
/// Everything here can be added, changed, switched off and deleted, with
/// Undo.

/// "People and connections": one row per connection, opening its page.
class ConnectionsSection extends ConsumerWidget {
  const ConnectionsSection({super.key, required this.tree});

  final Tree? tree;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connections = ref.watch(connectionsProvider).value ?? const [];
    final tree = this.tree;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSection(Strings.connectionsSection),
        if (connections.isEmpty) const _Empty(Strings.noConnections),
        for (final c in connections)
          ListTile(
            title: Text(Strings.connectionTitle(c.name, c.relation)),
            subtitle: Text(
              [
                Strings.connectionPlacesLine([
                  if (tree != null)
                    for (final id in c.liveNodeIds(tree))
                      placeLabel(tree, tree[id]!),
                ]),
                _sourceText(c.source),
                if (!c.enabled) Strings.off,
              ].join(Strings.separator),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ConnectionScreen(connectionId: c.id),
              ),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.person_add_alt),
          title: const Text(Strings.addConnection),
          onTap: () => _add(context, ref),
        ),
      ],
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final result = await askFields(
      context,
      title: Strings.addConnection,
      fields: const [
        (label: Strings.connectionName, hint: Strings.connectionNameHint),
        (
          label: Strings.connectionRelation,
          hint: Strings.connectionRelationHint,
        ),
      ],
      saveLabel: Strings.add,
    );
    final values = result?.values;
    if (values == null || !context.mounted) return;
    final id = await runAction(
      context,
      () => ref
          .read(connectionActionsProvider)
          .add(name: values[0], relation: values[1]),
    );
    if (id == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConnectionScreen(connectionId: id),
      ),
    );
  }
}

/// One connection: who they are, their other names, their places, whether
/// Sahai uses them, and Delete (E-024).
class ConnectionScreen extends ConsumerWidget {
  const ConnectionScreen({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connections = ref.watch(connectionsProvider).value;
    final tree = ref.watch(treeProvider).value;
    final c = connections?.where((c) => c.id == connectionId).firstOrNull;
    final actions = ref.read(connectionActionsProvider);
    if (c == null || tree == null) {
      return Scaffold(appBar: AppBar());
    }
    final places = [
      for (final p in c.places)
        if (tree[p.nodeId] case final node?) (link: p, node: node),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(c.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: Strings.deleteConnection,
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final navigator = Navigator.of(context);
              final done = await runAction(context, () async {
                await actions.delete(c.id);
                return true;
              });
              if (done == null) return;
              navigator.pop();
              showUndo(
                messenger,
                Strings.connectionDeleted,
                () => actions.restore(c.id),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(Strings.connectionTitle(c.name, c.relation)),
            subtitle: Text(
              [
                if (c.otherNames.isNotEmpty) c.otherNames.join(', '),
                _sourceText(c.source),
              ].join(Strings.separator),
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _edit(context, ref, c),
          ),
          SwitchListTile(
            title: const Text(Strings.useConnection),
            subtitle: const Text(Strings.useConnectionHint),
            value: c.enabled,
            onChanged: (on) =>
                runAction(context, () => actions.setEnabled(c.id, enabled: on)),
          ),
          const SettingsSection(Strings.connectionPlaces),
          if (places.isEmpty) const _Empty(Strings.noConnectionPlaces),
          for (final (:link, :node) in places)
            ListTile(
              title: Text(placeLabel(tree, node)),
              subtitle: Text(_sourceText(link.source)),
              trailing: IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                tooltip: Strings.removePlace(placeLabel(tree, node)),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final done = await runAction(context, () async {
                    await actions.unlink(link.id);
                    return true;
                  });
                  if (done == null) return;
                  showUndo(
                    messenger,
                    Strings.placeRemoved,
                    () => actions.restoreLink(link.id),
                  );
                },
              ),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text(Strings.addPlace),
            onTap: () async {
              final picked = await pickPlace(
                context,
                tree,
                except: {for (final p in places) p.node.id},
              );
              if (picked == null || !context.mounted) return;
              await runAction(context, () => actions.link(c.id, picked));
            },
          ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Connection c) async {
    final result = await askFields(
      context,
      title: Strings.editConnection,
      fields: [
        (label: Strings.connectionName, hint: Strings.connectionNameHint),
        (
          label: Strings.connectionRelation,
          hint: Strings.connectionRelationHint,
        ),
        (label: Strings.otherNames, hint: Strings.otherNamesHint),
      ],
      initial: [c.name, c.relation ?? '', c.otherNames.join(', ')],
    );
    final values = result?.values;
    if (values == null || !context.mounted) return;
    await runAction(
      context,
      () => ref
          .read(connectionActionsProvider)
          .edit(
            c.id,
            name: values[0],
            relation: values[1],
            otherNames: values[2].split(','),
          ),
    );
  }
}

/// A domain, project or stream to link, or null when closed.
Future<String?> pickPlace(
  BuildContext context,
  Tree tree, {
  Set<String> except = const {},
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (sheet) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheet).height * 0.85,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              Strings.choosePlace,
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
          ),
          for (final n in inTreeOrder(tree))
            if (n.type != NodeType.task &&
                SuggestModel.isCandidate(n) &&
                !except.contains(n.id))
              ListTile(
                title: Text(placeLabel(tree, n)),
                onTap: () => Navigator.of(sheet).pop(n.id),
              ),
        ],
      ),
    ),
  ),
);

/// "How captures are split": the joins and splits taught on cards (E-028).
class SplitRulesSection extends ConsumerWidget {
  const SplitRulesSection({super.key, required this.rules});

  final List<CaptureRule> rules;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = [
      for (final r in rules)
        if (r.kind.splits) r,
    ];
    final actions = ref.read(suggestActionsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSection(Strings.splitSection),
        if (shown.isEmpty) const _Empty(Strings.noSplitRules),
        for (final r in shown)
          LearnedRow(
            text: splitRuleText(r),
            subtitle: _sourceText(r.source),
            enabled: r.enabled,
            onEnabled: (on) => actions.setRuleEnabled(r.id, enabled: on),
            onTap: () => _edit(context, ref, r),
          ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, CaptureRule r) async {
    final actions = ref.read(suggestActionsProvider);
    final words = r.pattern.split(' ');
    final exact = r.pattern.contains('|');
    final result = await askFields(
      context,
      title: Strings.editSplitRule,
      message: exact ? splitRuleText(r) : null,
      fields: exact
          ? const []
          : r.kind == RuleKind.join
          ? const [
              (label: Strings.joinFirst, hint: ''),
              (label: Strings.joinSecond, hint: ''),
            ]
          : const [(label: Strings.splitWord, hint: '')],
      initial: exact ? const [] : words,
      canDelete: true,
    );
    if (result == null || !context.mounted) return;
    if (result.delete) {
      await _deleteRule(context, ref, r.id, Strings.ruleDeleted);
      return;
    }
    final values = result.values;
    if (values == null || exact) return;
    await runAction(
      context,
      () => actions.editSplitRule(r.id, values.join(' ')),
    );
  }
}

/// 'Keep "call …" and "tell …" together', 'Start a new item at "tell"',
/// 'Split "call mom | pay rent"'.
String splitRuleText(CaptureRule rule) {
  final pattern = rule.pattern;
  if (rule.kind == RuleKind.join) {
    final words = pattern.split(' ');
    return Strings.joinRule(words.first, words.last);
  }
  final bar = pattern.indexOf('|');
  if (bar < 0) return Strings.splitWordRule(pattern);
  final words = pattern.substring(0, bar).split(' ');
  final at = int.tryParse(pattern.substring(bar + 1)) ?? 1;
  return Strings.exactSplitRule(
    words.take(at).join(' '),
    words.skip(at).join(' '),
  );
}

Future<void> _deleteRule(
  BuildContext context,
  WidgetRef ref,
  String id,
  String message,
) async {
  final actions = ref.read(suggestActionsProvider);
  final messenger = ScaffoldMessenger.of(context);
  final done = await runAction(context, () async {
    await actions.deleteRule(id);
    return true;
  });
  if (done == null) return;
  showUndo(messenger, message, () => actions.restoreRule(id));
}

/// "Speech fixes": what the microphone mishears and what to write (E-025).
class SpeechFixesSection extends ConsumerWidget {
  const SpeechFixesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fixes = ref.watch(speechFixesProvider).value ?? const [];
    final actions = ref.read(speechFixActionsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSection(Strings.speechFixesSection),
        if (fixes.isEmpty) const _Empty(Strings.noSpeechFixes),
        for (final f in fixes)
          LearnedRow(
            text: Strings.speechFixText(f.heard, f.meant),
            subtitle: _sourceText(f.source),
            enabled: f.enabled,
            onEnabled: (on) => actions.setEnabled(f.id, enabled: on),
            onTap: () => _edit(context, ref, f),
          ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text(Strings.addSpeechFix),
          onTap: () => _add(context, ref),
        ),
      ],
    );
  }

  static const _fields = [
    (label: Strings.heardLabel, hint: Strings.heardHint),
    (label: Strings.meantLabel, hint: Strings.meantHint),
  ];

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final result = await askFields(
      context,
      title: Strings.addSpeechFix,
      fields: _fields,
      saveLabel: Strings.add,
    );
    final values = result?.values;
    if (values == null || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(speechFixActionsProvider).add(values[0], values[1]),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, SpeechFix f) async {
    final actions = ref.read(speechFixActionsProvider);
    final result = await askFields(
      context,
      title: Strings.editSpeechFix,
      fields: _fields,
      initial: [f.heard, f.meant],
      canDelete: true,
    );
    if (result == null || !context.mounted) return;
    if (result.delete) {
      final messenger = ScaffoldMessenger.of(context);
      final done = await runAction(context, () async {
        await actions.delete(f.id);
        return true;
      });
      if (done == null) return;
      showUndo(
        messenger,
        Strings.speechFixDeleted,
        () => actions.restore(f.id),
      );
      return;
    }
    final values = result.values;
    if (values == null) return;
    await runAction(
      context,
      () => actions.edit(f.id, heard: values[0], meant: values[1]),
    );
  }
}

/// A learned thing: tap to change or delete it, and a switch to turn it
/// off without losing it.
class LearnedRow extends StatelessWidget {
  const LearnedRow({
    super.key,
    required this.text,
    required this.subtitle,
    required this.enabled,
    required this.onEnabled,
    required this.onTap,
  });

  final String text;
  final String subtitle;
  final bool enabled;
  final Future<void> Function(bool on) onEnabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(text),
    subtitle: Text(subtitle),
    onTap: onTap,
    trailing: Semantics(
      label: Strings.useThis(text),
      child: Switch(
        value: enabled,
        onChanged: (on) => runAction(context, () => onEnabled(on)),
      ),
    ),
  );
}

String _sourceText(RuleSource source) =>
    source == RuleSource.learned ? Strings.learnedRule : Strings.manualRule;

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

typedef FieldSpec = ({String label, String hint});

/// A dialog of text fields, with Delete when [canDelete]. Null when
/// cancelled; otherwise the trimmed values, or `delete`.
Future<({List<String>? values, bool delete})?> askFields(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  List<String> initial = const [],
  String? message,
  bool canDelete = false,
  String saveLabel = Strings.save,
}) => showDialog(
  context: context,
  builder: (_) => _FieldsDialog(
    title: title,
    fields: fields,
    initial: initial,
    message: message,
    canDelete: canDelete,
    saveLabel: saveLabel,
  ),
);

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog({
    required this.title,
    required this.fields,
    required this.initial,
    required this.message,
    required this.canDelete,
    required this.saveLabel,
  });

  final String title;
  final List<FieldSpec> fields;
  final List<String> initial;
  final String? message;
  final bool canDelete;
  final String saveLabel;

  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  late final _controllers = [
    for (var i = 0; i < widget.fields.length; i++)
      TextEditingController(
        text: i < widget.initial.length ? widget.initial[i] : '',
      ),
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.message case final m?) Text(m),
          for (var i = 0; i < widget.fields.length; i++)
            TextField(
              controller: _controllers[i],
              autofocus: i == 0,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: widget.fields[i].label,
                hintText: widget.fields[i].hint.isEmpty
                    ? null
                    : widget.fields[i].hint,
              ),
            ),
        ],
      ),
    ),
    actions: [
      if (widget.canDelete)
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop((values: null, delete: true)),
          child: const Text(Strings.delete),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(Strings.cancel),
      ),
      if (widget.fields.isNotEmpty)
        ListenableBuilder(
          listenable: Listenable.merge(_controllers),
          builder: (context, _) => FilledButton(
            // Only the first field must be filled; others may stay empty.
            onPressed: _controllers.first.text.trim().isEmpty
                ? null
                : () => Navigator.of(context).pop((
                    values: [for (final c in _controllers) c.text.trim()],
                    delete: false,
                  )),
            child: Text(widget.saveLabel),
          ),
        ),
    ],
  );
}
