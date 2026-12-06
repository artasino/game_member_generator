import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/auto_match_type_service.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';
import 'package:game_member_generator/domain/services/rest_rotation_planner.dart';

void main() {
  final players = [
    for (var i = 0; i < 6; i++)
      Player(
        id: 'p$i',
        name: '選手$i',
        yomigana: '',
        gender: Gender.male,
        lateArrivalRound: i == 5 ? 3 : null,
      ),
  ];
  final [a, b, c, d, waiting, late] = players;
  const type = MatchType.maleDoubles;
  final first = Session(
    1,
    [Game(type, Team(a, b), Team(c, d))],
    restingPlayers: [waiting, late],
  );
  final second = first.copyWith(index: 2);
  final calculator = PlayerStatsCalculator();
  const service = AutoMatchTypeService();

  test(
    'pending arrivals are excluded from attendance averages and old rests',
    () {
      final pool = calculator.buildPool(allPlayers: players, sessions: [first]);
      expect(
        pool.filterAvailable().all.map((player) => player.id),
        isNot(contains(late.id)),
      );
      final plan = service.recommend(pool, 1, AutoCourtPolicy.balance)!;
      expect(plan.maleCount, 5);
      expect(plan.playerIds, isNot(contains(late.id)));
      expect(pool.getPlayer(late.id).stats.totalRests, 0);
      expect(Player.fromJson(late.toJson()).lateArrivalRound, 3);
    },
  );

  test('the first arrival takes priority over avoiding a consecutive rest', () {
    final playersWithRestriction = [
      ...players.take(5),
      late.copyWith(excludedPartnerId: waiting.id),
    ];
    final pool = calculator.buildPool(
      allPlayers: playersWithRestriction,
      sessions: [first, second],
    );
    final chosen = service.evaluate(pool, [type])!;
    expect(chosen.playerIds, contains(late.id));
    expect(chosen.playerIds, isNot(contains(waiting.id)));
    final rotation = RestRotationPlanner().plan(
      matchTypes: [type],
      pool: pool,
      baselineIds: chosen.playerIds,
      fixedMaleCount: 4,
    );
    expect(rotation.normal?.playerIds ?? chosen.playerIds, contains(late.id));
    if (rotation.exception case final exception?) {
      expect(exception.playerIds, contains(late.id));
    }
  });

  test('later appearances are compared with opportunities since arrival', () {
    final third = Session(
      3,
      [Game(type, Team(a, b), Team(waiting, late))],
      restingPlayers: [c, d],
    );
    final pool = calculator.buildPool(
      allPlayers: players,
      sessions: [first, second, third],
    );
    final lateStats = pool.getPlayer(late.id).stats;
    final regularStats = pool.getPlayer(c.id).stats;
    expect(lateStats.firstArrivalRound, isFalse);
    expect(lateStats.expectedAppearancesThousandths, 667);
    expect(lateStats.totalMatches, lessThan(regularStats.totalMatches));
    expect(
      lateStats.appearanceBalance,
      greaterThan(regularStats.appearanceBalance),
    );
  });
}
