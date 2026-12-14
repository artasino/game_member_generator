import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../algorithm/game_evaluator.dart';
import '../entities/game.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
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
        RotationSelection? exception,
      })> plan({
    required List<MatchType> matchTypes,
    required PlayerStatsPool playerStats,
    bool offerException = true,
    Set<String>? preferredPlayerIds,
    Set<String> forcedRestIds = const {},
    bool compareGendersSeparately = false,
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
    );

    Future<MatchGenerationResult> arrange(RotationSelection selection) async {
      final result = await _generateMatchSession(
        matchTypes: matchTypes,
        playerStats: pool,
        selectedPlayerIds: selection.playerIds,
      );
      return MatchGenerationResult(
        games: result.games,
        restingPlayers: baseline.restingPlayers
            .followedBy(
              pool.all
                  .where((p) => baselineIds.contains(p.id))
                  .map((p) => p.player),
            )
            .where((p) => !selection.playerIds.contains(p.id))
            .toList(growable: false),
      );
    }

    var normal = plan.normal == null ? baseline : await arrange(plan.normal!);
    final mixedGames =
        normal.games.where((game) => game.type == MatchType.mixedDoubles);
    final mixedIds = _playingIds(mixedGames);
    final pairedMixedIds = _pairedMixedIds(mixedGames);
    final recall = RestRotationPlanner().planMixedPairRecall(
      matchTypes: matchTypes,
      pool: pool,
      playingIds: plan.normal?.playerIds ?? baselineIds,
      mixedIds: mixedIds,
      pairedMixedIds: pairedMixedIds,
      forcedRestIds: forcedRestIds,
      fixedMaleCount: fixedMaleCount,
    );
    if (recall != null) {
      final recalled = await arrange(recall.selection);
      final games = GameEvaluator().prioritizeMixedPairs(
        recalled.games,
        recall.requiredMixedIds,
        pool,
      );
      if (_pairedMixedIds(games).containsAll(recall.requiredMixedIds)) {
        normal = MatchGenerationResult(
          games: games,
          restingPlayers: recalled.restingPlayers,
        );
      }
    }
    final exception = offerException ? plan.exception : null;
    return (
      normal: normal,
      alternative: exception == null ? null : await arrange(exception),
      exception: exception,
    );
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
              if (team.player1.mixedPartnerId == team.player2.id &&
                  team.player2.mixedPartnerId == team.player1.id &&
                  team.player1.gender != team.player2.gender) ...[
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
  ) async {
    ({RotationSelection? normal, RotationSelection? exception}) run() {
      return RestRotationPlanner().plan(
        matchTypes: matchTypes,
        pool: pool,
        baselineIds: baselineIds,
        fixedMaleCount: fixedMaleCount,
        forcedRestIds: forcedRestIds,
        compareGendersSeparately: compareGendersSeparately,
      );
    }

    return kIsWeb ? run() : await Isolate.run(run);
  }
}
