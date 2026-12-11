import '../entities/court_settings.dart';
import '../entities/match_type.dart';
import '../entities/player_with_stats.dart';
import 'childcare_rotation_planner.dart';
import 'match_making_service.dart';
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

/// 育児担当を入れ替えた試合を、通常の案と同じ休みの選び方で組む。
typedef ArrangeChildcareRound = Future<MatchGenerationResult> Function({
  required List<MatchType> matchTypes,
  required Set<String> preferredPlayerIds,
  required Set<String> childcareIds,
});

/// Builds the proposal only if changing childcare adds one consecutive rest.
Future<MatchAlternative?> buildChildcareAlternative({
  required MatchGenerationOption normal,
  required ChildcareOption? candidate,
  required String? restingId,
  required Iterable<PlayerWithStats> playersWithRestStreak,
  required ArrangeChildcareRound arrange,
}) async {
  if (candidate == null || restingId == null) return null;

  final settings =
      normal.settings.copyWith(matchTypes: candidate.recommendation.matchTypes);
  // 種目の提案が選んだ顔ぶれをそのまま使うと、次の試合を見ずに休む人が決まり、
  // 育児担当の相手まで休んで次の試合でどちらかがまた休むことがある。
  final result = await arrange(
    matchTypes: settings.matchTypes,
    preferredPlayerIds: candidate.recommendation.playerIds,
    childcareIds: candidate.childcareIds,
  );
  final playerIds = {
    for (final game in result.games) ...[
      game.teamA.player1.id,
      game.teamA.player2.id,
      game.teamB.player1.id,
      game.teamB.player2.id,
    ],
  };
  final extraRests = playersWithRestStreak
      .where((player) => !playerIds.contains(player.id))
      .toList();
  if (extraRests.length != 1 || extraRests.single.id != restingId) return null;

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
