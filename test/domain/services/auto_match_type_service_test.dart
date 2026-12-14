import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/services/auto_match_type_service.dart';

PlayerWithStats player(
  String id,
  Gender gender, {
  int played = 0,
  int streak = 0,
  bool oneRoundRest = false,
  bool departed = false,
  String? excluded,
}) =>
    PlayerWithStats(
      player: Player(
        id: id,
        name: id,
        yomigana: id,
        gender: gender,
        isMustRest: oneRoundRest,
        isEarlyDeparture: departed,
        excludedPartnerId: excluded,
      ),
      stats: PlayerStats(
        totalMatches: played,
        totalRests: streak,
        typeCounts: {},
        partnerCounts: {},
        opponentCounts: {},
        consecutiveRests: streak,
      ),
    );

void main() {
  const service = AutoMatchTypeService();
  final men = List.generate(4, (i) => player('m$i', Gender.male));

  test('出場条件が並ぶと未経験の相手を含む4人を選び、休み指定を守る', () {
    final players =
        List.generate(5, (i) => player('p$i', Gender.male, played: 1));
    final pool = PlayerStatsPool(players);
    const types = [MatchType.maleDoubles];
    final original = service.evaluate(pool, types)!.playerIds;
    final outsider = players.singleWhere((p) => !original.contains(p.id));
    for (final a in original) {
      for (final b in original) {
        if (a != b) pool.getPlayer(a).stats.opponentCounts[b] = 1;
      }
    }
    expect(service.evaluate(pool, types)!.playerIds, contains(outsider.id));
    expect(
        service.evaluate(pool, types, forcedRestIds: {outsider.id})!.playerIds,
        original);
    expect(service.evaluate(pool, types)!.playerIds.length, 4);
  });

  test('suggests FD on the same court when the requested gender is short', () {
    final pool = PlayerStatsPool([
      ...men.take(3),
      player('f0', Gender.female),
    ]);
    final alternative = service.suggestAlternative(
      pool,
      [MatchType.maleDoubles],
    )!;
    expect(alternative.matchTypes, [MatchType.fixedDoubles]);
    expect(alternative.playerIds, {'m0', 'm1', 'm2', 'f0'});
  });

  test('suggests fewer courts and keeps simultaneous restrictions', () {
    final pool = PlayerStatsPool([
      ...men,
      player('f0', Gender.female, excluded: 'm0'),
      for (var i = 1; i < 4; i++) player('f$i', Gender.female),
    ]);
    final alternative = service.suggestAlternative(
      pool,
      [MatchType.maleDoubles, MatchType.femaleDoubles],
      forcedRestIds: {'m0'},
    )!;
    expect(alternative.matchTypes, hasLength(1));
    expect(alternative.playerIds, hasLength(4));
    expect(alternative.playerIds, isNot(contains('m0')));
  });

  test('balanced policy prefers fewer mixed courts when outcomes tie', () {
    final pool = PlayerStatsPool([
      ...men,
      for (var i = 0; i < 4; i++) player('f$i', Gender.female),
    ]);

    expect(
      service.recommend(pool, 2, AutoCourtPolicy.balance)?.matchTypes,
      unorderedEquals([MatchType.maleDoubles, MatchType.femaleDoubles]),
    );
    expect(
      service.recommend(pool, 2, AutoCourtPolicy.mix)?.matchTypes,
      [MatchType.mixedDoubles, MatchType.mixedDoubles],
    );
  });

  test('avoids a longer rest even when the average gap would increase', () {
    final pool = PlayerStatsPool([
      ...men,
      player('f0', Gender.female, played: 3, streak: 2),
      player('f1', Gender.female, played: 3),
    ]);

    final recommendation = service.recommend(pool, 1, AutoCourtPolicy.balance)!;
    final types = recommendation.matchTypes;
    expect(types, [MatchType.mixedDoubles]);
    expect(recommendation.playerIds, contains('f0'));
    final reason = recommendation.reason! as AutoMatchRestReason;
    expect(reason.comparedTypes, [MatchType.maleDoubles]);
    expect((reason.streak, reason.comparedCount, reason.recommendedCount),
        (3, 1, 0));
  });

  test('prevents one three-round rest even if two players rest twice', () {
    final pool = PlayerStatsPool([
      for (var i = 0; i < 4; i++) player('m$i', Gender.male, streak: 1),
      player('f0', Gender.female, played: 3, streak: 2),
      player('f1', Gender.female, played: 3),
    ]);

    // MD leaves one three-round rest. XD leaves two two-round rests.
    final recommendation = service.recommend(pool, 1, AutoCourtPolicy.balance)!;
    final types = recommendation.matchTypes;
    expect(types, [MatchType.mixedDoubles]);
    final ids = recommendation.playerIds;
    expect(ids, containsAll(['f0', 'f1']));
    expect(ids.intersection({'m0', 'm1', 'm2', 'm3'}), hasLength(2));
  });

  test('minimizes the number of rests when the longest streak is equal', () {
    final pool = PlayerStatsPool([
      for (var i = 0; i < 4; i++) player('m$i', Gender.male, streak: 1),
      player('f0', Gender.female, streak: 1),
      player('f1', Gender.female),
    ]);

    // Both formats leave a longest rest of two rounds. MD leaves one
    // such rest; XD leaves two despite having the smaller average gap.
    expect(service.recommend(pool, 1, AutoCourtPolicy.balance)?.matchTypes,
        [MatchType.maleDoubles]);
  });

  test('uses projected averages when the rest profiles are equal', () {
    final pool = PlayerStatsPool([
      ...men,
      player('f0', Gender.female, played: 3),
      player('f1', Gender.female, played: 3),
    ]);

    final recommendation = service.recommend(pool, 1, AutoCourtPolicy.balance)!;
    expect(recommendation.matchTypes, [MatchType.maleDoubles]);
    final reason = recommendation.reason! as AutoMatchAverageReason;
    expect(reason.comparedTypes, [MatchType.mixedDoubles]);
    expect(reason.comparedGap, greaterThan(reason.recommendedGap));
  });

  test('one-round rest counts in the average while departure does not', () {
    PlayerStatsPool pool({required bool departed}) => PlayerStatsPool([
          ...men,
          player('f0', Gender.female),
          player('f1', Gender.female),
          player('f2', Gender.female,
              played: 6, oneRoundRest: !departed, departed: departed),
        ]);

    final resting = pool(departed: false);
    final departed = pool(departed: true);
    expect(service.recommend(resting, 1, AutoCourtPolicy.balance)?.matchTypes,
        [MatchType.maleDoubles]);
    final recommendation =
        service.recommend(departed, 1, AutoCourtPolicy.balance)!;
    final types = recommendation.matchTypes;
    expect(types, [MatchType.mixedDoubles]);
    expect(recommendation.playerIds, isNot(contains('f2')));
    expect(service.evaluate(resting, [MatchType.mixedDoubles])?.playerIds,
        isNot(contains('f2')));
  });

  test('childcare duty affects rest streaks but not the compared averages', () {
    final pool = PlayerStatsPool([
      ...men,
      player('f0', Gender.female),
      player('f1', Gender.female),
      player('caregiver', Gender.female, played: 6, streak: 1),
    ]);

    final recommendation = service.recommend(
      pool,
      1,
      AutoCourtPolicy.balance,
      forcedRestIds: {'caregiver'},
    )!;

    expect(recommendation.matchTypes, [MatchType.mixedDoubles]);
    expect(recommendation.playerIds, isNot(contains('caregiver')));
    // 種目は担当者を除いた平均で比べて混合にする。画面に出す人数と平均には
    // 担当者も含める。
    expect(recommendation.femaleCount, 3);
    expect(recommendation.projectedMaleAverage, 0.5);
    expect(recommendation.projectedFemaleAverage, closeTo(8 / 3, 1e-9));
    expect(recommendation.projectedAverageGap, closeTo(8 / 3 - 0.5, 1e-9));
    expect(recommendation.consecutiveRestStreaks, contains(2));
  });

  test('育児担当の夫婦は2人とも男女の平均から除く', () {
    // 夫2人が担当のとき、担当の夫だけを除くと、出場の少ない妻が女性の平均に
    // 残り、女性が遅れているように見えて女子ダブルスになっていた。
    final pool = PlayerStatsPool([
      for (var i = 0; i < 4; i++) player('m$i', Gender.male, played: 4),
      for (var i = 0; i < 4; i++) player('f$i', Gender.female, played: 4),
      player('h0', Gender.male, played: 2, excluded: 'w0'),
      player('w0', Gender.female, played: 2, excluded: 'h0'),
      player('h1', Gender.male, played: 2, excluded: 'w1'),
      player('w1', Gender.female, played: 2, excluded: 'h1'),
    ]);

    final recommendation = service.recommend(
      pool,
      1,
      AutoCourtPolicy.balance,
      forcedRestIds: {'h0', 'h1'},
    )!;

    expect(recommendation.matchTypes, [MatchType.mixedDoubles]);
    // 画面に出す人数と平均は、夫婦も含めた全員のもの。
    expect(recommendation.maleCount, 6);
    expect(recommendation.femaleCount, 6);
    expect(recommendation.projectedMaleAverage, closeTo(22 / 6, 1e-9));
    expect(recommendation.projectedFemaleAverage, closeTo(22 / 6, 1e-9));
  });

  test('respects a one-way exclusion across courts and fills feasible courts',
      () {
    final pool = PlayerStatsPool([
      ...men,
      player('f0', Gender.female, streak: 2, excluded: 'm0'),
      player('f1', Gender.female),
      player('f2', Gender.female),
      player('f3', Gender.female),
      player('f4', Gender.female),
    ]);

    final recommendation = service.recommend(pool, 2, AutoCourtPolicy.mix)!;
    final types = recommendation.matchTypes;
    expect(types, [MatchType.mixedDoubles, MatchType.mixedDoubles]);
    final ids = recommendation.playerIds;
    expect(ids, hasLength(8));
    expect(ids, isNot(contains('f0')));
    expect(recommendation.restrictedRestPlayerNames, ['f0']);
  });

  test('uses flexible doubles to fill a court under the mixed policy', () {
    final pool = PlayerStatsPool([
      ...men,
      player('m4', Gender.male),
      player('m5', Gender.male),
      player('f0', Gender.female),
      player('f1', Gender.female),
    ]);

    final recommendation = service.recommend(pool, 2, AutoCourtPolicy.mix)!;
    final types = recommendation.matchTypes;
    expect(types, [MatchType.mixedDoubles, MatchType.fixedDoubles]);
    expect(
        recommendation.playerIds,
        unorderedEquals(
          ['m0', 'm1', 'm2', 'm3', 'm4', 'm5', 'f0', 'f1'],
        ));
  });

  test('uses assigned gender totals to compare flexible doubles', () {
    final pool = PlayerStatsPool([
      for (var i = 0; i < 3; i++) player('m$i', Gender.male),
      for (var i = 0; i < 3; i++) player('f$i', Gender.female, played: 3),
    ]);

    final recommendation =
        service.recommend(pool, 1, AutoCourtPolicy.genderSeparated)!;
    final types = recommendation.matchTypes;
    expect(types, [MatchType.fixedDoubles]);
    final ids = recommendation.playerIds;
    expect(ids, hasLength(4));
    expect(ids, containsAll(['m0', 'm1', 'm2']));
  });

  test('reports projected averages and rest streaks for the chosen IDs', () {
    final pool = PlayerStatsPool([
      for (var i = 0; i < 4; i++) player('m$i', Gender.male, streak: 1),
      player('f0', Gender.female, played: 3, streak: 2),
      player('f1', Gender.female, played: 3),
      player('f2', Gender.female, played: 3, oneRoundRest: true, streak: 4),
      player('f3', Gender.female, played: 10, departed: true),
    ]);

    final result = service.recommend(pool, 1, AutoCourtPolicy.balance)!;
    expect(result.matchTypes, [MatchType.mixedDoubles]);
    expect(result.playerIds, containsAll(['f0', 'f1']));
    expect(result.consecutiveRestStreaks, [2, 2]);
    expect(result.maleCount, 4);
    expect(result.femaleCount, 3);
    expect(result.projectedMaleAverage, 0.5);
    expect(result.projectedFemaleAverage, closeTo(11 / 3, 1e-9));
    expect(result.projectedAverageGap, closeTo(11 / 3 - 0.5, 1e-9));
  });

  test('returns no recommendation when a restriction prevents a full court',
      () {
    final pool = PlayerStatsPool([
      player('m0', Gender.male, excluded: 'm1'),
      ...men.skip(1),
    ]);

    expect(service.recommend(pool, 1, AutoCourtPolicy.balance), isNull);
    expect(service.evaluate(pool, [MatchType.maleDoubles]), isNull);
  });
}
