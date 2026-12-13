import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/services/childcare_rotation_planner.dart';

void main() {
  const planner = ChildcareRotationPlanner();

  for (final policy in [
    AutoCourtPolicy.genderSeparated,
    AutoCourtPolicy.balance,
  ]) {
    test('${policy.name}: 夫婦の担当は、どちらの試合でも種目を多く選べる組み合わせにする', () {
      // 男9・女10・3面、夫婦2組（p0-p1, p2-p3）。夫2人が担当だと男7人になり
      // 男子ダブルス2面が組めない。夫1人＋妻1人なら、この試合も次の試合も
      // 男8・女9で、男子2面＋女子1面も男子1面＋女子2面も組める。
      final pool = PlayerStatsPool([
        for (var i = 0; i < 19; i++)
          PlayerWithStats(
            player: Player(
              id: 'p$i',
              name: '選手$i',
              yomigana: '',
              gender: i < 4
                  ? (i.isEven ? Gender.male : Gender.female)
                  : (i < 11 ? Gender.male : Gender.female),
              excludedPartnerId: i < 4 ? 'p${i ^ 1}' : null,
            ),
            stats: PlayerStats(
              totalMatches: 0,
              totalRests: 0,
              typeCounts: const {},
              partnerCounts: const {},
              opponentCounts: const {},
            ),
          ),
      ]);
      final plan = planner.plan(pool, 3, const [], policy: policy)!;
      final genders = {
        for (final id in plan.normal.childcareIds)
          pool.getPlayer(id).player.gender,
      };
      expect(genders, {Gender.male, Gender.female});
    });
  }

  test('直前の試合に担当の記録がなくても、さかのぼって交代する', () {
    // 休む側を指定せずに作り直した試合などは担当の記録が空になる。
    // そこで順番を見失うと、同じ親がまた担当になって続けて休む。
    final pool = PlayerStatsPool([
      for (var i = 0; i < 24; i++)
        PlayerWithStats(
          player: Player(
            id: 'p$i',
            name: '選手$i',
            yomigana: '',
            gender: i.isEven ? Gender.male : Gender.female,
            excludedPartnerId: i < 4 ? 'p${i ^ 1}' : null,
          ),
          stats: PlayerStats(
            totalMatches: 0,
            totalRests: 0,
            typeCounts: const {},
            partnerCounts: const {},
            opponentCounts: const {},
          ),
        ),
    ]);
    final plan = planner.plan(pool, 3, [
      Session(1, [], childcarePlayerIds: {'p1', 'p3'}),
      Session(2, [], childcarePlayerIds: {'p0', 'p2'}),
      Session(3, []),
    ])!;

    expect(plan.normal.childcareIds, {'p1', 'p3'});
  });

  test('offers exactly one repeat at the capacity boundary', () {
    final plan = planner.plan(_pool(24), 3, _history())!;

    expect(plan.normal.childcareIds, {'p0', 'p2'});
    expect(plan.normal.repetition, 2);
    expect(plan.alternative?.repetition, 0);
    expect(plan.restingId, anyOf('p1', 'p3'));
    for (final option in [plan.normal, plan.alternative!]) {
      expect(option.recommendation.matchTypes, hasLength(3));
      expect(option.recommendation.playerIds, hasLength(12));
      expect(
        option.childcareIds.intersection(option.recommendation.playerIds),
        isEmpty,
      );
    }
    expect(
      plan.normal.recommendation.playerIds
          .difference(plan.alternative!.recommendation.playerIds)
          .intersection({'p1', 'p3'}),
      {plan.restingId},
    );
  });

  for (final policy in [AutoCourtPolicy.genderSeparated, AutoCourtPolicy.mix]) {
    test('keeps ${policy.name} when offering a childcare alternative', () {
      final plan = planner.plan(_pool(24), 3, _history(), policy: policy)!;
      final allowed = policy == AutoCourtPolicy.mix
          ? {MatchType.mixedDoubles}
          : {MatchType.maleDoubles, MatchType.femaleDoubles};
      for (final option in [plan.normal, plan.alternative!]) {
        expect(option.recommendation.matchTypes, hasLength(3));
        expect(option.recommendation.matchTypes, everyElement(isIn(allowed)));
        expect(
            option.recommendation.playerIds.intersection(option.childcareIds),
            isEmpty);
      }
      expect(
          planner.plan(_pool(25), 3, _history(), policy: policy)?.alternative,
          isNull);
    });
  }

  test('pins a specified parent in both the normal and alternative plans', () {
    final plan = planner.plan(
      _pool(24),
      3,
      _history(),
      specifiedRestIds: {'p0'},
    )!;

    expect(plan.normal.childcareIds, {'p0', 'p2'});
    expect(plan.alternative!.childcareIds, {'p0', 'p3'});
    expect(plan.restingId, 'p3');
    for (final option in [plan.normal, plan.alternative!]) {
      expect(option.recommendation.playerIds, isNot(contains('p0')));
    }
  });

  test('suppresses the same improvement above twice the used capacity', () {
    final plan = planner.plan(_pool(25), 3, _history())!;
    expect(plan.normal.recommendation.matchTypes, hasLength(3));
    expect(plan.alternative, isNull);
  });

  test('suppresses an improvement below the freshness threshold', () {
    final plan = planner.plan(_pool(24), 3, _history().skip(2).toList())!;
    expect(plan.normal.repetition, 1);
    expect(plan.alternative, isNull);
  });

  test('childcare IDs survive serialization and are optional in old history',
      () {
    final original = _history().last;
    final json = original.toJson();
    expect(
        Session.fromJson(json).childcarePlayerIds, original.childcarePlayerIds);
    expect(
        Session.fromJson(json..remove('childcarePlayerIds')).childcarePlayerIds,
        isEmpty);
  });
}

PlayerStatsPool _pool(int count) => PlayerStatsPool([
      for (var i = 0; i < count; i++)
        PlayerWithStats(
          player: Player(
            id: 'p$i',
            name: '選手$i',
            yomigana: '',
            gender: i.isEven ? Gender.male : Gender.female,
            excludedPartnerId: i < 4 ? 'p${i ^ 1}' : null,
          ),
          stats: PlayerStats(
            totalMatches: 0,
            totalRests: i == 1 || i == 3 ? 1 : 0,
            typeCounts: const {},
            partnerCounts: const {},
            opponentCounts: const {},
            consecutiveRests: i == 1 || i == 3 ? 1 : 0,
          ),
        ),
    ]);

List<Session> _history() => [
      for (var i = 0; i < 4; i++)
        Session(i + 1, [],
            childcarePlayerIds: i.isEven ? {'p0', 'p2'} : {'p1', 'p3'}),
    ];
