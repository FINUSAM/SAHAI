import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../actions/capture_actions.dart';
import '../actions/connection_actions.dart';
import '../actions/node_actions.dart';
import '../actions/speech_fix_actions.dart';
import '../actions/suggest_actions.dart';
import '../data/app_database.dart';
import '../data/database.dart';
import '../data/settings.dart';
import '../engine/groups.dart';
import '../engine/settings.dart';
import '../engine/speech/speech_fixes.dart';
import '../engine/suggest/connections.dart';
import '../engine/suggest/learner.dart';
import '../engine/suggest/model.dart';
import '../engine/suggest/trust.dart';
import '../engine/tree.dart';
import '../engine/visibility.dart';
import '../notifications/reminders.dart';
import 'app_platform.dart';
import 'speech_input.dart';

/// The one source of "now". Tests override it with a fake (decision 0004).
final clockProvider = Provider<Clock>((ref) => const Clock());

/// `sahai.sqlite`, shared with the capture dialog (see [openAppDatabase]).
final databaseProvider = Provider<SahaiDatabase>((ref) {
  final db = openAppDatabase(clock: ref.watch(clockProvider));
  ref.onDispose(db.close);
  return db;
});

final nodeActionsProvider = Provider<NodeActions>(
  (ref) =>
      NodeActions(ref.watch(databaseProvider), clock: ref.watch(clockProvider)),
);

final captureActionsProvider = Provider<CaptureActions>(
  (ref) => CaptureActions(
    ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// The captures, newest first, with how many items each has made.
final capturesProvider = StreamProvider<List<CaptureEntry>>(
  (ref) => ref.watch(captureActionsProvider).watch(),
);

/// Smart capture's actions (M9, decision record 0011).
final suggestActionsProvider = Provider<SuggestActions>(
  (ref) => SuggestActions(
    ref.watch(databaseProvider),
    ref.watch(nodeActionsProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// People and other names Sahai knows, and their places (M10, E-024).
final connectionActionsProvider = Provider<ConnectionActions>(
  (ref) => ConnectionActions(
    ref.watch(databaseProvider),
    ref.watch(nodeActionsProvider),
    clock: ref.watch(clockProvider),
  ),
);

final connectionsProvider = StreamProvider<List<Connection>>(
  (ref) => ref.watch(connectionActionsProvider).watch(),
);

/// Sahai's own fixes for what speech recognition mishears (M10, E-025).
final speechFixActionsProvider = Provider<SpeechFixActions>(
  (ref) => SpeechFixActions(
    ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  ),
);

final speechFixesProvider = StreamProvider<List<SpeechFix>>(
  (ref) => ref.watch(speechFixActionsProvider).watch(),
);

/// The phone's on-device speech recogniser (M10, E-026). Tests override it.
final speechInputProvider = Provider<SpeechInput>(
  (ref) => ChannelSpeechInput(),
);

/// Whether the Capture tab offers the microphone.
final speechAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(speechInputProvider).available(),
);

/// The user's placement model, rebuilt after every change to the tree, the
/// corrections or the rules, so each fix teaches it at once.
final suggestModelProvider = StreamProvider<SuggestModel>(
  (ref) => ref.watch(suggestActionsProvider).watchModel(),
);

/// For each capture, the pieces already filed, dismissed or skipped.
final handledInputsProvider = StreamProvider<Map<String, Set<String>>>(
  (ref) => ref.watch(suggestActionsProvider).watchHandled(),
);

/// Trust per domain id.
final trustProvider = StreamProvider<Map<String, TrustStat>>(
  (ref) => ref.watch(suggestActionsProvider).watchTrust(),
);

/// The keyword and alias rules, learned and added.
final captureRulesProvider = StreamProvider<List<CaptureRule>>(
  (ref) => ref.watch(suggestActionsProvider).watchRules(),
);

/// The live, non-deleted tree. Every action that writes makes it emit again.
final treeProvider = StreamProvider<Tree>(
  (ref) => ref.watch(nodeActionsProvider).watchTree(),
);

/// The phone's notifications. Tests swap in a fake.
final remindersProvider = Provider<Reminders>(
  (ref) => PluginReminders(clock: ref.watch(clockProvider)),
);

/// Android's side of About and Send feedback. Tests swap in a fake.
final appPlatformProvider = Provider<AppPlatform>(
  (ref) => const ChannelAppPlatform(),
);

/// The size of the data Auto Backup copies, read each time Settings opens
/// (PRD 8.6, AT-112).
final dataSizeProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(databaseProvider).fileSizeBytes(),
);

/// The installed version, such as "0.7.0"; null if Android can't say.
final appVersionProvider = FutureProvider<String?>(
  (ref) => ref.watch(appPlatformProvider).version(),
);

/// The user's settings, with the PRD defaults until they change them.
final settingsProvider = StreamProvider<AppSettings>(
  (ref) => watchSettings(ref.watch(databaseProvider)),
);

/// Bumped when time alone may have changed the Summary: on resume and when
/// `nextChangeAt` arrives (`SummaryRefresher`).
final recomputeTickProvider = NotifierProvider<RecomputeTick, int>(
  RecomputeTick.new,
);

class RecomputeTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// The Summary, recomputed from the tree after every change and whenever
/// time may have changed it, and never stored (PRD 6).
final summaryProvider = Provider<AsyncValue<SummaryResult>>((ref) {
  final clock = ref.watch(clockProvider);
  ref.watch(recomputeTickProvider);
  final settings = ref.watch(settingsProvider).value ?? const AppSettings();
  return ref
      .watch(treeProvider)
      .whenData(
        (tree) =>
            computeSummary(tree, now: clock.now().toUtc(), settings: settings),
      );
});

/// The context groups, in their order (PRD 8.2).
final groupsProvider = StreamProvider<List<ContextGroup>>(
  (ref) => ref.watch(nodeActionsProvider).watchGroups(),
);

/// The tree, groups and saved slots the Summary Page is laid out from.
final summaryLayoutProvider = StreamProvider<SummaryLayout>(
  (ref) => ref.watch(nodeActionsProvider).watchSummaryLayout(),
);

/// The Summary in groups and saved order (PRD 8.2), recomputed like
/// [summaryProvider].
final arrangedSummaryProvider = Provider<AsyncValue<ArrangedSummary>>((ref) {
  final clock = ref.watch(clockProvider);
  ref.watch(recomputeTickProvider);
  final settings = ref.watch(settingsProvider).value ?? const AppSettings();
  return ref
      .watch(summaryLayoutProvider)
      .whenData(
        (layout) => ArrangedSummary(
          layout: layout,
          sections: layout.arrange(clock.now().toUtc(), settings),
        ),
      );
});

/// The Summary's sections with the layout they came from.
class ArrangedSummary {
  const ArrangedSummary({required this.layout, required this.sections});

  final SummaryLayout layout;
  final List<SummarySection> sections;

  Tree get tree => layout.tree;
  List<ContextGroup> get groups => layout.groups;

  /// Every card, top to bottom.
  Iterable<SummaryCard> get cards => sections.expand((s) => s.cards);

  /// Headers show only when a group other than the default list has cards
  /// (frames 1 and 2).
  bool get showsHeaders => sections.any((s) => s.group != null);

  /// The section holding [nodeId]'s card and its index there.
  (SummarySection, int)? find(String nodeId) {
    for (final section in sections) {
      final index = section.cards.indexWhere((c) => c.id == nodeId);
      if (index >= 0) return (section, index);
    }
    return null;
  }
}
