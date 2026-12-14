import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

void main() {
  final players = List.generate(
      12,
      (i) => Player(
          id: 'p$i',
          name: 'p$i',
          yomigana: '',
          gender: i < 6 ? Gender.male : Gender.female,
          excludedPartnerId: i < 2 ? 'p${1 - i}' : null));
  Game game(MatchType type, int a, int b, int c, int d) =>
      Game(type, Team(players[a], players[b]), Team(players[c], players[d]));
  const md = MatchType.maleDoubles;
  final one = game(md, 0, 2, 3, 4);
  int target(Session session, int i) => PlayerStatsCalculator()
      .buildPool(allPlayers: players, sessions: [session])
      .getPlayer('p$i')
      .stats
      .expectedAppearancesThousandths;

  test('4枠6人で制限ペアは各0.5、残る4人は各0.75。育児担当も共有枠に含む', () {
    final round = Session(1, [one],
        restingPlayers: [players[1], players[5]], childcarePlayerIds: {'p1'});
    expect([for (var i = 0; i < 6; i++) target(round, i)],
        [500, 500, 750, 750, 750, 750]);
  });
  test('出場率が半分を下回れば制限ペアにも全員と同じ期待値を使う', () {
    final round = Session(1, [
      one
    ], restingPlayers: [
      players[1],
      ...players.skip(5).map((p) => p.copyWith(gender: Gender.male))
    ], childcarePlayerIds: {
      'p1'
    });
    expect(target(round, 0), 333);
    expect(target(round, 1), 333);
    expect(target(round, 5), 333);
  });
  test('相手が一時休みの場合や手動で2人とも出た回は上限を適用しない', () {
    final round = Session(1, [one],
        restingPlayers: [players[1].copyWith(isMustRest: true), players[5]]);
    expect(target(round, 0), 800);
    expect(target(round, 1), 0);
    final manual =
        Session(1, [game(md, 0, 1, 2, 3)], restingPlayers: [players[4]]);
    expect(target(manual, 1), 800);
  });
  test('同性枠に対する混合の比率を出場した回だけ足し、FDを除外する', () {
    final mixed = game(MatchType.mixedDoubles, 4, 6, 5, 7);
    final pool =
        PlayerStatsCalculator().buildPool(allPlayers: players, sessions: [
      Session(1, [
        game(md, 0, 1, 2, 3),
        mixed,
        game(MatchType.fixedDoubles, 8, 9, 10, 11)
      ]),
      Session(2, [mixed])
    ]);
    expect(pool.getPlayer('p0').stats.expectedMixed, closeTo(1 / 3, 1e-8));
    expect(pool.getPlayer('p4').stats.expectedMixed, closeTo(4 / 3, 1e-8));
    expect(pool.getPlayer('p6').stats.expectedMixed, 2);
    expect(pool.getPlayer('p8').stats.expectedMixed, isNull);
  });

  test('男子のみの回は女子に不足を積み上げず、FDなら全員に配分する', () {
    final waiting = [players[5], players[6]];
    final male = Session(1, [one], restingPlayers: waiting);
    expect(target(male, 6), 0);
    expect(target(male, 5), 800);
    final flexible = Session(1, [game(MatchType.fixedDoubles, 0, 2, 3, 4)],
        restingPlayers: waiting);
    expect(target(flexible, 6), 667);
  });
  test('混合で男子全員が必要な回は相互制限の相手に二重配分しない', () {
    final man = players[0].copyWith(excludedPartnerId: 'p8');
    final woman = players[8].copyWith(excludedPartnerId: 'p0');
    final round = Session(1, [
      Game(MatchType.mixedDoubles, Team(man, players[6]),
          Team(players[2], players[7]))
    ], restingPlayers: [
      woman,
      players[9]
    ]);
    expect(target(round, 0), 1000);
    expect(target(round, 8), 0);
    expect(target(round, 9), 667);
  });
  test('混合固定ペアの片方に同性種目がない場合、両者に混合1回を割り当てる', () {
    final man = players[4].copyWith(mixedPartnerId: 'p6');
    final woman = players[6].copyWith(mixedPartnerId: 'p4');
    final pool =
        PlayerStatsCalculator().buildPool(allPlayers: players, sessions: [
      Session(1, [
        game(md, 0, 1, 2, 3),
        Game(MatchType.mixedDoubles, Team(man, woman),
            Team(players[5], players[7]))
      ])
    ]);
    expect(pool.getPlayer('p4').stats.expectedMixed, 1);
    expect(pool.getPlayer('p6').stats.expectedMixed, 1);
    expect(pool.getPlayer('p0').stats.expectedMixed, closeTo(0.2, 1e-8));
  });

  test('混合の機会は異性のみ。固定ペア、休憩、FDは自由に組める機会から除く', () {
    final a = players[0].copyWith(mixedPartnerId: 'p6');
    final b = players[6].copyWith(mixedPartnerId: 'p0');
    final history = Session(1, [
      Game(MatchType.mixedDoubles, Team(a, b), Team(players[2], players[7])),
      game(MatchType.mixedDoubles, 3, 8, 4, 9),
      game(MatchType.fixedDoubles, 1, 5, 10, 11),
    ]);
    final pool =
        PlayerStatsCalculator().buildPool(allPlayers: players, sessions: [
      history,
      Session(2, [one], restingPlayers: [players[7]])
    ]);
    expect(pool.getPlayer('p7').stats.partnerOpportunities,
        {'p2': 1, 'p3': 1, 'p4': 1});
    expect(pool.getPlayer('p6').stats.partnerOpportunities, isEmpty);
    expect(pool.getPlayer('p5').stats.partnerOpportunities, isEmpty);
  });

  test('未経験同士なら、同じ種目に出る機会が少なかったペアを優先', () {
    // 0と3は別コート。どちらの案にも対戦の重複はない。
    final men = players.map((p) => p.copyWith(gender: Gender.male)).toList();
    Game doubles(int a, int b, int c, int d) =>
        Game(md, Team(men[a], men[b]), Team(men[c], men[d]));
    final pool = PlayerStatsCalculator().buildPool(allPlayers: men, sessions: [
      Session(1, [doubles(0, 2, 4, 6), doubles(3, 7, 8, 9)])
    ]);
    final stats = {for (final p in pool.all) p.id: p};
    final evaluator = GameEvaluator();
    double score(Game g) => evaluator.calculateGameDiversityPenalty(g, stats);
    final best = evaluator.getBestGameForFour(md, [
      for (final i in [0, 3, 5, 1]) pool.getPlayer("p$i")
    ]);
    expect(best.game.teamA.player2.id, isNot("p3"));
    expect(score(doubles(0, 5, 3, 1)), lessThan(score(doubles(0, 3, 5, 1))));
    expect(score(doubles(0, 2, 5, 1)), greaterThan(score(doubles(0, 3, 5, 1))));
  });

  test('出場と種目で過不足の符号をそろえ、種目の補正だけを1回に制限する', () {
    const shortage = OpportunityBalance(2, 3.25);
    expect(shortage.thousandths, -1250);
    expect(shortage.capped, -1);
    const excess = OpportunityBalance(3, 2.75);
    expect(excess.thousandths, 250);
    expect(excess.capped, 0.25);
  });
}
