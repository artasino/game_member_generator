import '../entities/court_settings.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import 'childcare_rotation_planner.dart';
import 'match_making_service.dart';
import 'match_rotation_service.dart';
import 'rest_rotation_planner.dart';

typedef MatchGenerationOption = ({
  CourtSettings settings,
  MatchGenerationResult result,
  Set<String> childcareIds,
});

typedef AdditionalRest = ({String playerId, String name, int rounds});

enum MatchAlternativeKind { childcare, rotation }

typedef MatchAlternative = ({
  MatchGenerationOption option,
  MatchAlternativeKind kind,
  List<AdditionalRest> additionalRests,
});

/// Builds the proposal only if changing childcare adds one consecutive rest.
Future<MatchAlternative?> buildChildcareAlternative({
  required MatchGenerationOption normal,
  required PlayerStatsPool pool,
  required ChildcareOption? candidate,
  required String? restingId,
  required Iterable<PlayerWithStats> playersWithRestStreak,
  required GenerateMatchSession generateSession,
}) async {
  if (candidate == null || restingId == null) return null;

  final playerIds = candidate.recommendation.playerIds;
  final extraRests = playersWithRestStreak
      .where((player) => !playerIds.contains(player.id))
      .toList();
  if (extraRests.length != 1 || extraRests.single.id != restingId) return null;

  final settings =
      normal.settings.copyWith(matchTypes: candidate.recommendation.matchTypes);
  final result = await generateSession(
    matchTypes: settings.matchTypes,
    playerStats: pool,
    selectedPlayerIds: playerIds,
  );
  return (
    option: (
      settings: settings,
      result: result,
      childcareIds: candidate.childcareIds
    ),
    kind: MatchAlternativeKind.childcare,
    additionalRests: [
      (playerId: restingId, name: extraRests.single.name, rounds: 2)
    ],
  );
}

/// Converts an eligible rotation result into an option for the operator.
MatchAlternative? buildRotationAlternative({
  required MatchGenerationOption normal,
  required MatchGenerationResult? generated,
  required RotationSelection? selection,
  required Iterable<PlayerWithStats> playersWithRestStreak,
}) {
  if (generated == null || selection == null) return null;

  return (
    option: (
      settings: normal.settings,
      result: generated,
      childcareIds: normal.childcareIds,
    ),
    kind: MatchAlternativeKind.rotation,
    additionalRests: [
      for (final player in playersWithRestStreak)
        if (!selection.playerIds.contains(player.id))
          (
            playerId: player.id,
            name: player.name,
            rounds: player.stats.consecutiveRests + 1,
          ),
    ],
  );
}
