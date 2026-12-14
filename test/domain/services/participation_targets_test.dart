import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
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
    final round = Session(1, [one],
        restingPlayers: [players[1], ...players.skip(5)],
        childcarePlayerIds: {'p1'});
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
}
