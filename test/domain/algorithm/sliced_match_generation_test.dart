import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

List<List<String>> _layout(List<Game> games) => [
      for (final game in games)
        [
          game.type.name,
          game.teamA.player1.id,
          game.teamA.player2.id,
          game.teamB.player1.id,
          game.teamB.player2.id,
        ],
    ];

BalancedMatchAlgorithm _algorithm(
  int seed, {
  Duration sliceBudget = StochasticCourtAssignmentAlgorithm.defaultSliceBudget,
}) =>
    BalancedMatchAlgorithm(
      courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
        gameEvaluator: GameEvaluator(),
        seed: seed,
        sliceBudget: sliceBudget,
      ),
    );

void main() {
  final roster = [
    for (var i = 0; i < 24; i++)
      Player(
        id: 'p$i',
        name: 'p$i',
        yomigana: '',
        gender: i.isEven ? Gender.male : Gender.female,
      ),
  ];
  final history = [
    Session(1, [
      Game(MatchType.mixedDoubles, Team(roster[0], roster[1]),
          Team(roster[2], roster[3])),
      Game(MatchType.maleDoubles, Team(roster[4], roster[6]),
          Team(roster[8], roster[10])),
    ]),
  ];
  final pool =
      PlayerStatsCalculator().buildPool(allPlayers: roster, sessions: history);
  const types = [
    MatchType.maleDoubles,
    MatchType.femaleDoubles,
    MatchType.mixedDoubles,
  ];

  test('sliced generation matches the synchronous result for the same seed',
      () async {
    final originalBudget = AppConfig.loopCount;
    AppConfig.loopCount = 1000;
    addTearDown(() => AppConfig.loopCount = originalBudget);

    for (final seed in [3, 17, 42]) {
      final sync =
          _algorithm(seed).generateMatches(matchTypes: types, playerPool: pool);
      // 毎回区切っても、乱数の使い方が変わらず同じ結果になる。
      var pauses = 0;
      final sliced = await _algorithm(seed, sliceBudget: Duration.zero)
          .generateMatchesInSlices(
        matchTypes: types,
        playerPool: pool,
        pause: () async => pauses++,
      );

      expect(_layout(sliced), _layout(sync), reason: 'seed $seed');
      // 最後の1回のあとは区切らない。
      expect(pauses, AppConfig.loopCount - 1);
    }
  });

  test('sliced generation pauses only after the time budget runs out',
      () async {
    final originalBudget = AppConfig.loopCount;
    AppConfig.loopCount = 1000;
    addTearDown(() => AppConfig.loopCount = originalBudget);

    // 区切るまでの時間を長くすると、一度も止まらずに同じ結果を出す。
    for (final seed in [3, 17]) {
      final sync =
          _algorithm(seed).generateMatches(matchTypes: types, playerPool: pool);
      var pauses = 0;
      final sliced =
          await _algorithm(seed, sliceBudget: const Duration(hours: 1))
              .generateMatchesInSlices(
        matchTypes: types,
        playerPool: pool,
        pause: () async => pauses++,
      );
      expect(_layout(sliced), _layout(sync), reason: 'seed $seed');
      expect(pauses, 0);
    }
  });
}
