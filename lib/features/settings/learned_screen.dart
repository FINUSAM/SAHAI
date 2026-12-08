import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/settings.dart';
import '../../engine/node_type.dart';
import '../../engine/settings.dart';
import '../../engine/suggest/learner.dart';
import '../../engine/suggest/model.dart';
import '../../engine/tree.dart';
import '../../shared/strings.dart';
import '../../shared/time.dart';
import '../capture/place_picker_screen.dart';
import '../explorer/action_feedback.dart';
import '../explorer/explorer_rows.dart';
import 'learned_sections.dart';
import 'setting_widgets.dart';

/// "What Sahai has learned" (M9, E-022, E-023): whether it files on its
/// own, how sure it is in each domain, the people it knows (M10), the rules
/// it uses, how it splits captures, its speech fixes, and Forget.
class LearnedScreen extends ConsumerWidget {
  const LearnedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    final tree = ref.watch(treeProvider).value;
    final trust = ref.watch(trustProvider).value ?? const {};
    final rules = ref.watch(captureRulesProvider).value ?? const [];
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final domains = tree?.roots ?? const <TreeNode>[];
    final shown = [
      if (tree != null)
        for (final r in rules)
          if (tree[r.nodeId] case final node?)
            if (SuggestModel.isCandidate(node)) (rule: r, node: node),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.learnedTitle)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.auto_awesome_outlined),
            title: const Text(Strings.autoFile),
            subtitle: const Text(Strings.autoFileHint),
            value: settings.autoFile,
            onChanged: (on) => saveSettings(
              ref.read(databaseProvider),
              nowMillis: utcMillis(ref.read(clockProvider)),
              autoFile: on,
            ),
          ),
          const SettingsSection(Strings.howSureSection),
          if (domains.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(Strings.noDomainsYet, style: muted),
            ),
          for (final d in domains)
            ListTile(
              title: Text(d.title),
              subtitle: Text(
                Strings.trustLine(
                  trust[d.id]?.unchanged ?? 0,
                  trust[d.id]?.count ?? 0,
                  trusted: trust[d.id]?.trusted ?? false,
                ),
              ),
            ),
          ConnectionsSection(tree: tree),
          const SettingsSection(Strings.rulesSection),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(Strings.noRules, style: muted),
            ),
          for (final (:rule, :node) in shown)
            _RuleRow(rule: rule, text: ruleText(rule, tree!, node)),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text(Strings.addRule),
            enabled: tree != null && tree.roots.isNotEmpty,
            onTap: () => _addRule(context, ref, tree!),
          ),
          SplitRulesSection(rules: rules),
          const SpeechFixesSection(),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: const Text(Strings.forgetLearning),
            subtitle: const Text(Strings.forgetLearningHint),
            onTap: () => _forget(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _addRule(BuildContext context, WidgetRef ref, Tree tree) async {
    final added = await showDialog<({String word, String nodeId})>(
      context: context,
      builder: (_) => _AddRuleDialog(tree: tree),
    );
    if (added == null || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(suggestActionsProvider).addRule(added.word, added.nodeId),
    );
  }

  Future<void> _forget(BuildContext context, WidgetRef ref) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(Strings.forgetTitle),
        content: const Text(Strings.forgetBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(Strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(Strings.forget),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await ref.read(suggestActionsProvider).forgetLearning();
    if (context.mounted) showMessage(context, Strings.forgotten);
  }
}

/// 'Text with "aslam" goes to Work › Freelance' or '"office" means Work'.
String ruleText(CaptureRule rule, Tree tree, TreeNode node) =>
    switch (rule.kind) {
      RuleKind.keyword => Strings.keywordRule(
        rule.pattern,
        placeLabel(tree, node),
      ),
      RuleKind.alias => Strings.aliasRule(rule.pattern, placeLabel(tree, node)),
      RuleKind.join || RuleKind.split => splitRuleText(rule),
    };

class _RuleRow extends ConsumerWidget {
  const _RuleRow({required this.rule, required this.text});

  final CaptureRule rule;
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(suggestActionsProvider);
    return SwitchListTile(
      secondary: IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: Strings.deleteRule(text),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          final done = await runAction(context, () async {
            await actions.deleteRule(rule.id);
            return true;
          });
          if (done == null) return;
          showUndo(
            messenger,
            Strings.ruleDeleted,
            () => actions.restoreRule(rule.id),
          );
        },
      ),
      title: Text(text),
      subtitle: Text(
        rule.source == RuleSource.learned
            ? Strings.learnedRule
            : Strings.manualRule,
      ),
      value: rule.enabled,
      onChanged: (on) => runAction(
        context,
        () => actions.setRuleEnabled(rule.id, enabled: on),
      ),
    );
  }
}

/// A word and the domain, project or stream it sends text to.
class _AddRuleDialog extends StatefulWidget {
  const _AddRuleDialog({required this.tree});

  final Tree tree;

  @override
  State<_AddRuleDialog> createState() => _AddRuleDialogState();
}

class _AddRuleDialogState extends State<_AddRuleDialog> {
  final _word = TextEditingController();
  String? _place;

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tree = widget.tree;
    final places = [
      for (final n in inTreeOrder(tree))
        if (n.type != NodeType.task && SuggestModel.isCandidate(n)) n,
    ];
    return AlertDialog(
      title: const Text(Strings.addRule),
      contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 0),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                controller: _word,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: Strings.ruleWord,
                  hintText: Strings.ruleWordHint,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
              child: Text(
                Strings.rulePlace,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            RadioGroup<String>(
              groupValue: _place,
              onChanged: (id) => setState(() => _place = id),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final p in places)
                    RadioListTile<String>(
                      value: p.id,
                      title: Text(placeLabel(tree, p)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(Strings.cancel),
        ),
        ValueListenableBuilder(
          valueListenable: _word,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isEmpty || _place == null
                ? null
                : () =>
                      Navigator.of(context)
                          .pop((word: value.text, nodeId: _place!)),
            child: const Text(Strings.add),
          ),
        ),
      ],
    );
  }
}
