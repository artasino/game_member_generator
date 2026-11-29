import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/penalty_weights.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';

void main() {
  final evaluator = GameEvaluator();

  test('strong penalties begin at the ceiling of players per slot', () {
    expect(GameEvaluator.strongRestThreshold(20, 12), 2);
    expect(GameEvaluator.strongRestThreshold(24, 12), 2);
    expect(GameEvaluator.strongRestThreshold(26, 12), 3);
    expect(GameEvaluator.strongRestThreshold(37, 12), 4);
  });

  test('over-capacity rounds still penalize repeated rests below the threshold',
      () {
    double penalty(int previousRests, int availablePlayers) =>
        evaluator.calculateConsecutiveRestPenalty(
          [_player(0, previousRests: previousRests)],
          strongRestThreshold:
              GameEvaluator.strongRestThreshold(availablePlayers, 12),
        );

    expect(penalty(0, 26), 0);
    expect(penalty(1, 24), PenaltyWeights.consecutiveRestPenalty);
    expect(penalty(1, 26), PenaltyWeights.shortConsecutiveRestPenalty);
    expect(penalty(2, 26), PenaltyWeights.consecutiveRestPenalty);
    expect(penalty(3, 26), greaterThan(penalty(2, 26)));
  });

  test('session scoring uses the full roster when deriving the threshold', () {
    double score(int availablePlayers, int previousRests) =>
        evaluator.evaluateSession(
          matchTypes: List.filled(3, MatchType.maleDoubles),
          selectedMales: List.generate(12, (i) => _player(i)),
          benchMales: List.generate(
            availablePlayers - 12,
            (i) => _player(i + 12, previousRests: i == 0 ? previousRests : 0),
          ),
          selectedFemales: const [],
          benchFemales: const [],
        ).score;

    expect(score(24, 1) - score(24, 0), PenaltyWeights.consecutiveRestPenalty);
    expect(score(26, 1) - score(26, 0),
        PenaltyWeights.shortConsecutiveRestPenalty);
  });
}

PlayerWithStats _player(int index, {int previousRests = 0}) => PlayerWithStats(
      player: Player(
        id: 'p$index',
        name: '選手$index',
        yomigana: '',
        gender: Gender.male,
      ),
      stats: PlayerStats(
        totalMatches: 0,
        totalRests: previousRests,
        typeCounts: const {},
        partnerCounts: const {},
        opponentCounts: const {},
        restedLastTime: previousRests > 0,
        consecutiveRests: previousRests,
      ),
    );
