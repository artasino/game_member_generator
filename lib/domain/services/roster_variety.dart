import 'dart:math';

import '../algorithm/automatic_match_constraints.dart';
import 'court_balance.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';

/// 同じ出場優先度の選手間で、同じコートに入る相手の幅を広げる。
class RosterVariety {
  static bool protectsMixedAllocation(
          PlayerStatsPool pool, List<MatchType> types) =>
      types.contains(MatchType.mixedDoubles) ||
      pool.active.arrived.filterAvailable().all.any((p) =>
          p.player.mixedPartnerId != null ||
          (p.stats.typeCounts[MatchType.mixedDoubles] ?? 0) > 0);

  static Set<String> refine(PlayerStatsPool pool, List<MatchType> types,
      Set<String> selected, Set<String> forcedRest,
      {int maxPasses = 3}) {
    final available = pool.active.arrived
        .filterAvailable()
        .all
        .where((p) => !forcedRest.contains(p.id))
        .toList();
    if (available.length <= selected.length ||
        !available.any((p) => p.stats.totalMatches > 0)) {
      return selected;
    }
    // 混合の呼び寄せと種目別の配分が絡む場合、同席だけで交換を重ねない。
    final protectMixed = protectsMixedAllocation(pool, types);
    final protectedIds = <String>{};
    if (protectMixed) {
      for (final p in available) {
        for (final partner in [
          p.player.sameGenderPartnerId,
          p.player.mixedPartnerId,
        ]) {
          if (partner != null) protectedIds.addAll([p.id, partner]);
        }
      }
    }
    final byId = {for (final p in available) p.id: p};
    final exclusions = <String, Set<String>>{};
    final fixedPartners = <String, Set<String>>{};
    final distinctTypes = types.toSet();
    for (final p in available) {
      final excluded = p.player.excludedPartnerId;
      if (excluded != null && excluded != p.id && byId.containsKey(excluded)) {
        exclusions.putIfAbsent(p.id, () => {}).add(excluded);
        exclusions.putIfAbsent(excluded, () => {}).add(p.id);
      }
      for (final type in distinctTypes) {
        final partner =
            byId[AutomaticMatchConstraints.fixedPartnerId(p.player, type)];
        if (partner != null &&
            AutomaticMatchConstraints.isFixedPair(
                p.player, partner.player, type)) {
          fixedPartners.putIfAbsent(p.id, () => {}).add(partner.id);
        }
      }
    }
    final mixed = types.contains(MatchType.mixedDoubles) ||
        types.contains(MatchType.fixedDoubles);
    final balance = CourtBalance(available);
    final needs = <String, double>{};
    double need(PlayerWithStats a) => needs.putIfAbsent(a.id, () {
          var total = 0.0;
          var peers = 0;
          for (final b in available) {
            if (a.id == b.id ||
                a.player.gender != b.player.gender ||
                a.player.excludedPartnerId == b.id ||
                b.player.excludedPartnerId == a.id) {
              continue;
            }
            total += a.stats.courtNovelty(b.id);
            peers++;
          }
          return peers == 0 ? 0 : total / peers;
        });
    double potential(PlayerWithStats a, PlayerWithStats b) {
      final same = a.player.gender == b.player.gender;
      if (!same && !mixed) return 0;
      final missed = same && a.stats.courtCount(b.id) == 0
          ? a.stats.missedJointAppearances[b.id] ?? 0
          : 0;
      final opportunity = missed / (missed + 4);
      return opportunity +
          (same ? 2 : 1) *
              (a.stats.courtNovelty(b.id) - 0.25 * balance.excess(a, b)) *
              (1 + need(a) + need(b));
    }

    bool samePriority(PlayerWithStats a, PlayerWithStats b) =>
        !protectedIds.contains(a.id) &&
        !protectedIds.contains(b.id) &&
        a.player.gender == b.player.gender &&
        a.stats.firstArrivalRound == b.stats.firstArrivalRound &&
        a.stats.consecutiveRests == b.stats.consecutiveRests &&
        a.stats.appearanceBalance == b.stats.appearanceBalance;

    Set<String> improve(Set<String> roster) {
      final playing = available.where((p) => roster.contains(p.id)).toList();
      final bench = available.where((p) => !roster.contains(p.id)).toList();

      bool preservesConstraints(String a, String b, [String? c, String? d]) {
        bool isPlaying(String id) =>
            id == b || id == d || (id != a && id != c && roster.contains(id));

        // Keep the same active reciprocal fixed pairs; with the same gender
        // counts this preserves the feasible court assignments by type.
        for (final removed in [a, if (c != null) c]) {
          if (fixedPartners[removed]?.any(roster.contains) ?? false) {
            return false;
          }
        }
        for (final added in [b, if (d != null) d]) {
          if (fixedPartners[added]?.any(isPlaying) ?? false) return false;
          if (exclusions[added]?.any(isPlaying) ?? false) return false;
        }
        return true;
      }

      final swaps = <(PlayerWithStats, PlayerWithStats, double)>[];
      var gain = 1e-9;
      var best = roster;
      for (final a in playing) {
        for (final b in bench) {
          if (!samePriority(a, b)) continue;
          var delta = 0.0;
          for (final other in playing) {
            if (other.id == a.id) continue;
            delta += potential(b, other) - potential(a, other);
          }
          swaps.add((a, b, delta));
          if (delta > gain && preservesConstraints(a.id, b.id)) {
            best = {...roster}
              ..remove(a.id)
              ..add(b.id);
            gain = delta;
          }
        }
      }
      if (!identical(best, roster)) return best;

      const maxDoubleSwapChecks = 4096;
      final pairs = swaps.length * (swaps.length - 1) ~/ 2;
      if (pairs > maxDoubleSwapChecks) {
        // Sample the full candidate list with a reproducible order independent
        // of registration. Keep the exhaustive order when it fits the budget.
        swaps.sort((left, right) {
          final byOutgoing = left.$1.id.compareTo(right.$1.id);
          return byOutgoing != 0
              ? byOutgoing
              : left.$2.id.compareTo(right.$2.id);
        });
        swaps.shuffle(Random(0));
      }
      final checks = min(pairs, maxDoubleSwapChecks);
      var i = 0;
      var rowStart = 0;
      for (var check = 0; check < checks; check++) {
        final index = check * pairs ~/ checks;
        while (index >= rowStart + swaps.length - i - 1) {
          rowStart += swaps.length - i - 1;
          i++;
        }
        final j = i + 1 + index - rowStart;
        final (a, b, firstDelta) = swaps[i];
        final (c, d, secondDelta) = swaps[j];
        if (a.id == c.id || b.id == d.id) continue;

        // 各単独交換が数えた相手を、同時交換後の組み合わせに補正する。
        final delta = firstDelta +
            secondDelta -
            (potential(b, c) - potential(a, c)) -
            (potential(d, a) - potential(c, a)) +
            potential(b, d) -
            potential(a, c);
        if (delta > gain && preservesConstraints(a.id, b.id, c.id, d.id)) {
          best = {...roster}
            ..remove(a.id)
            ..remove(c.id)
            ..add(b.id)
            ..add(d.id);
          gain = delta;
        }
      }
      return best;
    }

    var roster = selected;
    for (var pass = 0;
        pass < (protectMixed ? min(1, maxPasses) : maxPasses);
        pass++) {
      final improved = improve(roster);
      if (identical(improved, roster)) break;
      roster = improved;
    }
    return roster;
  }
}
