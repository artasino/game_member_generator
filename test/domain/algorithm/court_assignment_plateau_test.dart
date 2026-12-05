import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';

class _PlateauEvaluator extends GameEvaluator {
  int evaluations = 0;
  late Set<String> originalFirstCourt;

  @override
  SessionScore evaluateSession({
    required List<MatchType> matchTypes,
    required List<PlayerWithStats> selectedMales,
    required List<PlayerWithStats> benchMales,
    required List<PlayerWithStats> selectedFemales,
    required List<PlayerWithStats> benchFemales,
    int? strongRestThreshold,
    List<Set<String>> previousMaleSelections = const [],
    List<Set<String>> previousFemaleSelections = const [],
  }) {
    final firstCourt = selectedMales.take(4).map((p) => p.player.id).toSet();
    if (evaluations++ == 0) originalFirstCourt = firstCourt;
    final moved = firstCourt.difference(originalFirstCourt).length;
    return SessionScore(moved >= 2 ? 0 : 1, []);
  }
}

void main() {
  test('reaches a better layout beyond one swap within the same budget', () {
    final originalBudget = AppConfig.loopCount;
    AppConfig.loopCount = 128;
    addTearDown(() => AppConfig.loopCount = originalBudget);
    final players = [
      for (var i = 0; i < 8; i++)
        PlayerWithStats(
          player: Player(
            id: '$i',
            name: '$i',
            yomigana: '',
            gender: Gender.male,
          ),
          stats: PlayerStats(
            totalMatches: 0,
            totalRests: 0,
            typeCounts: {},
            partnerCounts: {},
            opponentCounts: {},
          ),
        ),
    ];
    final evaluator = _PlateauEvaluator();
    final algorithm = StochasticCourtAssignmentAlgorithm(
      gameEvaluator: evaluator,
      seed: 42,
    );

    final best = algorithm.searchBestAssignment(
      types: const [MatchType.maleDoubles, MatchType.maleDoubles],
      mustMales: players,
      mustFemales: const [],
      candidateMales: const [],
      candidateFemales: const [],
      requiredMale: 8,
      requiredFemale: 0,
    );

    // A single swap can replace at most one member of the first court.
    expect(best.score, 0);
    expect(evaluator.evaluations, AppConfig.loopCount + 1);
  });
}
