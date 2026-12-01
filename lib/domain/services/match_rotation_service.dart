import 'dart:isolate';

import 'package:flutter/foundation.dart';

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
    final baselineIds = {
      for (final game in baseline.games) ...[
        game.teamA.player1.id,
        game.teamA.player2.id,
        game.teamB.player1.id,
        game.teamB.player2.id,
      ],
    };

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

    final normal = plan.normal == null ? baseline : await arrange(plan.normal!);
    final exception = offerException ? plan.exception : null;
    return (
      normal: normal,
      alternative: exception == null ? null : await arrange(exception),
      exception: exception,
    );
  }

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
