import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/group_history.dart';
import 'package:game_member_generator/domain/algorithm/penalty_weights.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

void main() {
  test('キーは順序や区切り文字に依存しない', () {
    expect(GroupHistory.key(['a', 'b:c']), GroupHistory.key(['b:c', 'a']));
    expect(
        GroupHistory.key(['a', 'b:c']), isNot(GroupHistory.key(['a:b', 'c'])));
  });
  test('6人から4人を選ぶと避けられない2人の一致を差し引く', () {
    final selected = {'a', 'b', 'c', 'd'};
    expect(
        GroupHistory.repeatedPairs(selected, {'a', 'b', 'e', 'f'},
            population: 6),
        0);
    expect(
        GroupHistory.repeatedPairs(selected, {'a', 'b', 'c', 'f'},
            population: 6),
        2);
    expect(
        GroupHistory.overlap(
            selected,
            [
              {'a', 'b', 'c', 'f'},
              selected
            ],
            6),
        16);
  });
  test('直近の重複と累計を別々に数える', () {
    final current = {'a', 'b', 'c'};
    final recent = GroupHistory.pairRepetitions(current, [
      {'a', 'b'},
      {'d', 'e'},
      {'a', 'c'},
    ]);
    expect(recent, (count: 2, recentBonus: 2));
  });

  test('対戦と休みの直近履歴は累計が同じ場合に差をつける', () {
    final players = List.generate(7,
        (i) => Player(id: '$i', name: '$i', yomigana: '', gender: Gender.male));
    final [a, b, c, d, e, f, g] = players;
    const type = MatchType.maleDoubles;
    final first = Game(type, Team(a, b), Team(c, d));
    final last = Game(type, Team(a, b), Team(c, e));
    final pool = PlayerStatsCalculator().buildPool(
      allPlayers: players,
      sessions: [
        Session(1, [first], restingPlayers: [f, e]),
        Session(2, [last], restingPlayers: [f, d]),
      ],
    );
    final stats = {for (final player in pool.all) player.id: player};
    expect(stats[a.id]!.stats.opponentCounts[d.id], 1);
    expect(stats[a.id]!.stats.opponentCounts[e.id], 1);
    expect(stats[a.id]!.stats.recentOpponentWeights[d.id], 1);
    expect(stats[a.id]!.stats.recentOpponentWeights[e.id], 2);
    expect(stats[f.id]!.stats.restTogetherCounts[d.id], 1);
    expect(stats[f.id]!.stats.restTogetherCounts[e.id], 1);

    final evaluator = GameEvaluator();
    expect(
      evaluator.calculateRestTogetherPenalty([stats[f.id]!, stats[d.id]!]),
      greaterThan(
        evaluator.calculateRestTogetherPenalty([stats[f.id]!, stats[e.id]!]),
      ),
    );
    expect(
      evaluator.calculateGameDiversityPenalty(
        Game(type, Team(a, b), Team(e, g)),
        stats,
      ),
      greaterThan(evaluator.calculateGameDiversityPenalty(
        Game(type, Team(a, b), Team(d, g)),
        stats,
      )),
    );
  });

  test('組み方が違っても4人の再登場を1面ごとに1回減点する', () {
    final players = List.generate(5,
        (i) => Player(id: '$i', name: '$i', yomigana: '', gender: Gender.male));
    const fd = MatchType.fixedDoubles;
    final game =
        Game(fd, Team(players[0], players[1]), Team(players[2], players[3]));
    final pool =
        PlayerStatsCalculator().buildPool(allPlayers: players, sessions: [
      for (var i = 1; i <= 3; i++) Session(i, [game])
    ]);
    final key = GroupHistory.key(['1', '2', '3', '0']);
    expect(pool.getPlayer('3').stats.quartetWeights[key], 6);
    final evaluator = GameEvaluator();
    final score = evaluator.getBestGameForFour(fd, [
      for (final id in ['3', '1', '2', '0']) pool.getPlayer(id)
    ]).score;
    expect(
        score,
        4 * (PenaltyWeights.typeImbalance + PenaltyWeights.sameTypeAsPrevious) +
            6 * PenaltyWeights.quartetRepeat);
  });
}
