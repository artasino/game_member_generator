import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../algorithm/automatic_match_constraints.dart';
import '../algorithm/game_evaluator.dart';
import '../entities/game.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import 'match_alternative.dart' show partnerRepeatCount;
import 'court_balance.dart';
import 'roster_variety.dart';
import 'match_making_service.dart';
import 'rest_rotation_planner.dart';

typedef GenerateMatchSession = Future<MatchGenerationResult> Function({
  required List<MatchType> matchTypes,
  required PlayerStatsPool playerStats,
  Set<String>? selectedPlayerIds,
});

/// Turns attendance adjustments into playable rounds using the supplied generator.
class MatchRotationService {
  const MatchRotationService(this._generateMatchSession);

  final GenerateMatchSession _generateMatchSession;

  /// Evaluates an upcoming round before either option is saved.
  Future<
      ({
        MatchGenerationResult normal,
        MatchGenerationResult? alternative,
      })> plan({
    required List<MatchType> matchTypes,
    required PlayerStatsPool playerStats,
    bool offerException = true,
    Set<String>? preferredPlayerIds,
    Set<String> forcedRestIds = const {},
    bool compareGendersSeparately = false,
    Map<String, int> previousExtraRests = const {},
  }) async {
    final baseline = await _generateMatchSession(
      matchTypes: matchTypes,
      playerStats: playerStats,
      selectedPlayerIds: preferredPlayerIds,
    );
    final pool = playerStats.active;
    final baselineIds = _playingIds(baseline.games);

    final fixedMaleCount = preferredPlayerIds == null
        ? null
        : pool.males.all.where((p) => baselineIds.contains(p.id)).length;
    final plan = await _planRotation(
      matchTypes,
      pool,
      baselineIds,
      fixedMaleCount,
      forcedRestIds,
      compareGendersSeparately,
      previousExtraRests,
    );

    Future<MatchGenerationResult> arrange(Set<String> playerIds) async {
      final result = await _generateMatchSession(
        matchTypes: matchTypes,
        playerStats: pool,
        selectedPlayerIds: playerIds,
      );
      return MatchGenerationResult(
        games: result.games,
        restingPlayers: baseline.restingPlayers
            .followedBy(
              pool.all
                  .where((p) => baselineIds.contains(p.id))
                  .map((p) => p.player),
            )
            .where((p) => !playerIds.contains(p.id))
            .toList(growable: false),
      );
    }

    var normal =
        plan.normal == null ? baseline : await arrange(plan.normal!.playerIds);
    // 休みの調整後にもう一つだけ候補を配置し、実際の4人組で比較する。
    if (preferredPlayerIds != null &&
        !RosterVariety.protectsMixedAllocation(pool, matchTypes)) {
      final currentIds = _playingIds(normal.games);
      final refined = RosterVariety.refine(
        pool,
        matchTypes,
        currentIds,
        forcedRestIds,
        maxPasses: 2,
      );
      if (!setEquals(currentIds, refined)) {
        final candidate = await arrange(refined);
        if (improvesPlacement(normal.games, candidate.games, pool)) {
          normal = candidate;
        }
      }
    }
    final mixedGames =
        normal.games.where((game) => game.type == MatchType.mixedDoubles);
    final mixedIds = _playingIds(mixedGames);
    final pairedMixedIds = _pairedMixedIds(mixedGames);
    final recall = RestRotationPlanner().planMixedPairRecall(
      matchTypes: matchTypes,
      pool: pool,
      playingIds: _playingIds(normal.games),
      mixedIds: mixedIds,
      pairedMixedIds: pairedMixedIds,
      forcedRestIds: forcedRestIds,
      fixedMaleCount: fixedMaleCount,
    );
    if (recall != null) {
      final recalled = await arrange(recall.selection.playerIds);
      final games = GameEvaluator().prioritizeMixedPairs(
        recalled.games,
        recall.requiredMixedIds,
        pool,
      );
      final eligible = {
        for (final player in pool.filterAvailable().all)
          if (recall.selection.playerIds.contains(player.id))
            player.id: player.player,
      };
      final error = AutomaticMatchConstraints.assignmentError(
        games: games,
        types: matchTypes,
        eligible: eligible,
      );
      if (error == null &&
          _pairedMixedIds(games).containsAll(recall.requiredMixedIds)) {
        normal = MatchGenerationResult(
          games: games,
          restingPlayers: recalled.restingPlayers,
        );
      }
    }
    final exception = offerException ? plan.exception : null;
    return (
      normal: normal,
      alternative:
          exception == null ? null : await arrange(exception.playerIds),
    );
  }

  @visibleForTesting
  static bool improvesPlacement(
    List<Game> current,
    List<Game> candidate,
    PlayerStatsPool pool,
  ) {
    if (partnerRepeatCount(candidate, pool) >
        partnerRepeatCount(current, pool)) {
      return false;
    }
    final players = pool.active.arrived.filterAvailable().all;
    final byId = {for (final player in players) player.id: player};
    final evaluator = GameEvaluator();
    double penalty(List<Game> games) => games.fold<double>(
          0,
          (sum, game) =>
              sum + evaluator.calculateGameDiversityPenalty(game, byId),
        );
    return CourtBalance.cost(candidate, byId) <
            CourtBalance.cost(current, byId) - 1e-9 &&
        penalty(candidate) <= penalty(current);
  }

  static Set<String> _playingIds(Iterable<Game> games) => {
        for (final game in games) ...[
          game.teamA.player1.id,
          game.teamA.player2.id,
          game.teamB.player1.id,
          game.teamB.player2.id,
        ],
      };

  static Set<String> _pairedMixedIds(Iterable<Game> games) => {
        for (final game in games)
          if (game.type == MatchType.mixedDoubles)
            for (final team in [game.teamA, game.teamB])
              if (AutomaticMatchConstraints.isFixedPair(
                team.player1,
                team.player2,
                game.type,
              )) ...[
                team.player1.id,
                team.player2.id,
              ],
      };

  static Future<({RotationSelection? normal, RotationSelection? exception})>
      _planRotation(
    List<MatchType> matchTypes,
    PlayerStatsPool pool,
    Set<String> baselineIds,
    int? fixedMaleCount,
    Set<String> forcedRestIds,
    bool compareGendersSeparately,
    Map<String, int> previousExtraRests,
  ) async {
    ({RotationSelection? normal, RotationSelection? exception}) run() {
      return RestRotationPlanner().plan(
        matchTypes: matchTypes,
        pool: pool,
        baselineIds: baselineIds,
        fixedMaleCount: fixedMaleCount,
        forcedRestIds: forcedRestIds,
        compareGendersSeparately: compareGendersSeparately,
        previousExtraRests: previousExtraRests,
      );
    }

    return kIsWeb ? run() : await Isolate.run(run);
  }
}
