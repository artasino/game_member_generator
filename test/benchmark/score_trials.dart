import 'dart:math';

import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';

/// 製品と同じペア決定後に、配置比較で使う対戦重複だけを半減する。
class HalfCourtOpponents extends GameEvaluator {
  GameScore _adjust(GameScore result, Iterable<PlayerWithStats> players) {
    if (result.game.type == MatchType.fixedDoubles) return result;
    final costs =
        courtSearchCosts(result.game, {for (final p in players) p.id: p});
    return GameScore(result.score - costs['opponents']!, result.game);
  }

  @override
  GameScore getBestGameForFour(MatchType type, List<PlayerWithStats> p) =>
      _adjust(super.getBestGameForFour(type, p), p);

  @override
  GameScore getBestMixedGame(
          MatchType type, List<PlayerWithStats> ms, List<PlayerWithStats> fs) =>
      _adjust(super.getBestMixedGame(type, ms, fs), ms.followedBy(fs));

  @override
  Map<String, double> courtSearchCosts(
      Game game, Map<String, PlayerWithStats> stats) {
    final costs = super.courtSearchCosts(game, stats);
    if (costs.containsKey('opponents')) {
      costs['opponents'] = costs['opponents']! / 2;
    }
    return costs;
  }
}

/// 参加可能な同性について、未同席率と同席枠の未活用率を等分する。
PlayerStatsPool blendSlotDeficit(PlayerStatsPool pool) {
  final eligible = pool.active.arrived.filterAvailable().all;
  double deficit(PlayerWithStats a) {
    var peers = 0, slots = 0, met = 0;
    for (final b in eligible) {
      if (a.id == b.id ||
          a.player.gender != b.player.gender ||
          a.player.excludedPartnerId == b.id ||
          b.player.excludedPartnerId == a.id) {
        continue;
      }
      peers++;
      final n = a.stats.courtCount(b.id);
      slots += n;
      if (n > 0) met++;
    }
    if (peers == 0) return 0;
    final unmet = (peers - met) / peers;
    if (slots == 0) return unmet;
    final wasted = 1 - met / min(slots, peers);
    return unmet + 0.5 * (wasted - unmet);
  }

  final deficits = <String, double>{};
  for (final gender in Gender.values) {
    final group = {
      for (final p in eligible)
        if (p.player.gender == gender) p.id: deficit(p)
    };
    if (group.isEmpty) continue;
    final mean = group.values.reduce((a, b) => a + b) / group.length;
    for (final entry in group.entries) {
      deficits[entry.key] = max(0.0, entry.value - mean);
    }
  }
  return PlayerStatsPool([
    for (final p in pool.all)
      PlayerWithStats(
          player: p.player, stats: _withDeficit(p.stats, deficits[p.id] ?? 0))
  ],
      previousMaleSelections: pool.previousMaleSelections,
      previousFemaleSelections: pool.previousFemaleSelections);
}

PlayerStats _withDeficit(PlayerStats s, double deficit) => PlayerStats(
      totalMatches: s.totalMatches,
      expectedAppearancesThousandths: s.expectedAppearancesThousandths,
      awaitingArrival: s.awaitingArrival,
      firstArrivalRound: s.firstArrivalRound,
      totalRests: s.totalRests,
      typeCounts: s.typeCounts,
      expectedMixed: s.expectedMixed,
      quartetWeights: s.quartetWeights,
      partnerCounts: s.partnerCounts,
      recentPartnerWeights: s.recentPartnerWeights,
      opponentCounts: s.opponentCounts,
      coAppearanceCounts: s.coAppearanceCounts,
      missedJointAppearances: s.missedJointAppearances,
      sameGenderCoverageDeficit: deficit,
      hadVariableCourtCapacity: s.hadVariableCourtCapacity,
      restTogetherCounts: s.restTogetherCounts,
      recentOpponentWeights: s.recentOpponentWeights,
      recentRestTogetherWeights: s.recentRestTogetherWeights,
      restedLastTime: s.restedLastTime,
      sessionsSinceLastRest: s.sessionsSinceLastRest,
      consecutiveRests: s.consecutiveRests,
      lastMatchType: s.lastMatchType,
    );
