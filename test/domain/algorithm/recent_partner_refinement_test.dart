import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

void main() {
  final roster = [
    for (final id in ['a', 'b', 'c', 'd', 'x', 'y'])
      Player(id: id, name: id, yomigana: '', gender: Gender.male),
  ];
  final [a, b, c, d, x, y] = roster;
  const type = MatchType.maleDoubles;
  final repeated = Game(type, Team(a, b), Team(c, d));
  final nextPairing = Game(type, Team(a, c), Team(b, d));

  for (final (extraOlderMeetings, shouldChange) in [(0, true), (3, false)]) {
    test('refines recent pairs within the cumulative cap ($extraOlderMeetings)',
        () {
      // ABだけが直近のペア。ACとBDの合計が上限の200点ちょうど、または
      // それを超えるようにし、ADとBCはどちらも十分に繰り返しておく。
      final earlyGames = [
        Game(type, Team(b, d), Team(x, y)),
        for (var i = 0; i < 1 + extraOlderMeetings; i++)
          Game(type, Team(a, c), Team(x, y)),
        for (var i = 0; i < 5; i++) Game(type, Team(a, d), Team(x, y)),
      ];
      final history = [
        for (final (i, game) in earlyGames.indexed) Session(i + 1, [game]),
        Session(earlyGames.length + 1, [Game(type, Team(b, c), Team(x, y))]),
        Session(earlyGames.length + 2, [Game(type, Team(a, b), Team(x, y))]),
      ];
      final pool = PlayerStatsCalculator().buildPool(
        allPlayers: roster,
        sessions: history,
      );
      final players = roster.take(4).map((p) => pool.getPlayer(p.id)).toList();
      expect(players.first.stats.recentPartnerWeights, {'b': 2});

      final evaluator = GameEvaluator();
      final baseline = evaluator.getBestGameForFour(type, players).game;
      expect(baseline.teamA.player2.id, 'b');

      final originalBudget = AppConfig.loopCount;
      AppConfig.loopCount = 32;
      addTearDown(() => AppConfig.loopCount = originalBudget);
      final result = StochasticCourtAssignmentAlgorithm(
        gameEvaluator: evaluator,
        seed: 42,
      ).searchBestAssignment(
        types: const [type],
        mustMales: players,
        mustFemales: const [],
        candidateMales: const [],
        candidateFemales: const [],
        requiredMale: 4,
        requiredFemale: 0,
      );

      Set<Set<String>> pairs(Game game) => {
            {game.teamA.player1.id, game.teamA.player2.id},
            {game.teamB.player1.id, game.teamB.player2.id},
          };
      final expected = shouldChange ? nextPairing : repeated;
      expect(pairs(result.games.single), unorderedEquals(pairs(expected)));
      expect(result.games.single.type, type);
    });
  }
}
