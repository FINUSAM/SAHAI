import 'model.dart';

/// How often a domain's recent suggestions were accepted unchanged (M9).
class TrustStat {
  const TrustStat({required this.count, required this.unchanged});

  /// How many of the last [window] placements in the domain are counted.
  final int count;
  final int unchanged;

  double get rate => count == 0 ? 0 : unchanged / count;

  /// Trusted enough to file with no question asked.
  bool get trusted => count >= minimumCount && rate >= minimumRate;

  static const window = 20;
  static const minimumCount = 10;
  static const minimumRate = 0.9;
}

/// Trust per domain from [corrections], over each domain's last
/// [TrustStat.window] placements. Accepted as suggested and filed
/// automatically (and not undone) count for it; edited and undone count
/// against. Dismissed and duplicate say nothing about placement and are
/// left out.
Map<String, TrustStat> domainTrust(Iterable<Correction> corrections) {
  final byDomain = <String, List<Correction>>{};
  for (final c in corrections) {
    final domainId = c.outcome == CorrectionOutcome.undone
        ? c.suggestedPath.firstOrNull?.nodeId ?? c.finalDomainId
        : c.finalDomainId;
    if (domainId == null) continue;
    if (c.outcome == CorrectionOutcome.dismissed ||
        c.outcome == CorrectionOutcome.duplicate) {
      continue;
    }
    (byDomain[domainId] ??= []).add(c);
  }
  return {
    for (final e in byDomain.entries)
      e.key: _stat(
        (e.value..sort((a, b) => b.at.compareTo(a.at)))
            .take(TrustStat.window)
            .toList(),
      ),
  };
}

TrustStat _stat(List<Correction> recent) => TrustStat(
  count: recent.length,
  unchanged: recent
      .where(
        (c) =>
            c.outcome == CorrectionOutcome.accepted ||
            c.outcome == CorrectionOutcome.autoFiled,
      )
      .length,
);

/// Whether [suggestion] may be filed with no question asked: the setting is
/// on, every level already exists (Sahai never creates places on its own),
/// it isn't a likely duplicate, and its domain is trusted.
bool canAutoFile(
  Suggestion suggestion,
  Map<String, TrustStat> trust, {
  required bool enabled,
}) {
  if (!enabled || !suggestion.allExisting || suggestion.duplicate != null) {
    return false;
  }
  return trust[suggestion.domain.nodeId]?.trusted ?? false;
}
