import 'package:flutter_test/flutter_test.dart';

import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

import 'score_trials.dart';

void main() {
  final players = List.generate(8,
      (i) => Player(id: '$i', name: '$i', yomigana: '', gender: Gender.male));
  Game md(int i) => Game(MatchType.maleDoubles,
      Team(players[i], players[i + 1]), Team(players[i + 2], players[i + 3]));
  final history = [
    Session(1, [md(0), md(4)]),
    Session(2, [md(0)], restingPlayers: players.skip(4).toList()),
  ];
  final pool =
      PlayerStatsCalculator().buildPool(allPlayers: players, sessions: history);

  test('同数の相手と同席した場合、枠の重複が多い側に試験補正が付く', () {
    final trial = blendSlotDeficit(pool);
    expect(
        pool.getPlayer('0').stats.sameGenderCoverageDeficit, closeTo(0, 1e-9));
    expect(trial.getPlayer('0').stats.sameGenderCoverageDeficit,
        closeTo(0.125, 1e-9));
    expect(trial.getPlayer('4').stats.sameGenderCoverageDeficit, 0);
  });

  test('対戦の重みをコート比較だけで減らし、ペア選択と診断の整合性を保つ', () {
    final four = [for (var i = 0; i < 4; i++) pool.getPlayer('$i')];
    final byId = {for (final p in four) p.id: p};
    final standard = GameEvaluator();
    final trial = HalfCourtOpponents();
    final a = standard.getBestGameForFour(MatchType.maleDoubles, four);
    final b = trial.getBestGameForFour(MatchType.maleDoubles, four);
    expect(a.game.teamA.player2.id, b.game.teamA.player2.id);
    final costs = trial.courtSearchCosts(b.game, byId);
    expect(costs['opponents'], greaterThan(0));
    expect(a.score - b.score, closeTo(costs['opponents']!, 1e-8));
    expect(b.score, closeTo(costs.values.reduce((a, b) => a + b), 1e-8));
  });
}
