// 次のラウンドまで見た休みの選び方。
// 今のラウンドの休みが同じなら、次のラウンドで連続休みになる人
// （同時出場制限の2人に限らない）が少ない選び方にする。
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/services/rest_rotation_planner.dart';

PlayerWithStats member(
  String id,
  Gender gender, {
  String? excludedPartnerId,
  int consecutiveRests = 0,
  int totalMatches = 0,
}) =>
    PlayerWithStats(
      player: Player(
        id: id,
        name: id,
        yomigana: '',
        gender: gender,
        excludedPartnerId: excludedPartnerId,
      ),
      stats: PlayerStats(
        totalMatches: totalMatches,
        totalRests: 0,
        typeCounts: {},
        partnerCounts: {},
        opponentCounts: {},
        consecutiveRests: consecutiveRests,
      ),
    );

/// 男子ダブルス1面。parent0 と parent1 は同時出場制限のペア。
PlayerStatsPool menWithParents(int others) => PlayerStatsPool([
      member('parent0', Gender.male, excludedPartnerId: 'parent1'),
      member('parent1', Gender.male, excludedPartnerId: 'parent0'),
      for (var i = 0; i < others; i++) member('m$i', Gender.male),
    ]);

void main() {
  final planner = RestRotationPlanner();

  test('同時出場制限の2人がそろって休むと次に片方が連続休みになるなら、片方を出す', () {
    // 7人で4人出場。2人とも休むと、次のラウンドで片方がまた休む。
    final result = planner.plan(
      matchTypes: [MatchType.maleDoubles],
      pool: menWithParents(5),
      baselineIds: {'m0', 'm1', 'm2', 'm3'},
    );

    final playing = result.normal!.playerIds;
    expect(playing, hasLength(4));
    expect(playing.intersection({'parent0', 'parent1'}), hasLength(1));
  });

  test('2人そろって休んでも次のラウンドの連続休みが増えないなら、そのままにする', () {
    // 10人で4人出場。6人休むので、次のラウンドでは誰を選んでも2人が連続で休む。
    final result = planner.plan(
      matchTypes: [MatchType.maleDoubles],
      pool: menWithParents(8),
      baselineIds: {'m0', 'm1', 'm2', 'm3'},
    );

    expect(result.normal, isNull);
    expect(result.exception, isNull);
  });

  test('同時出場制限がなくても、次のラウンドで連続休みになる人が出る選び方は避ける', () {
    // 混合ダブルスと男女問わずダブルスの2面（女性は最大6人まで出場できる）。
    // 男性3人・女性12人。男性3人を出すと女性が7人休み、次のラウンドで
    // 女性1人がまた休む。男性2人・女性6人なら次は休んだ全員が出られる。
    final pool = PlayerStatsPool([
      for (var i = 0; i < 3; i++) member('m$i', Gender.male),
      for (var i = 0; i < 12; i++) member('f$i', Gender.female),
    ]);
    final result = planner.plan(
      matchTypes: [MatchType.mixedDoubles, MatchType.fixedDoubles],
      pool: pool,
      baselineIds: {'m0', 'm1', 'm2', 'f0', 'f1', 'f2', 'f3', 'f4'},
    );

    final playing = result.normal!.playerIds;
    expect(playing, hasLength(8));
    expect(playing.where((id) => id.startsWith('m')), hasLength(2));
    expect(playing.where((id) => id.startsWith('f')), hasLength(6));
    expect(result.normal!.longestRest, 1);
  });

  test('次のラウンドで連続休みが出なければ、今の選び方を変えない', () {
    final pool = PlayerStatsPool([
      for (var i = 0; i < 3; i++) member('m$i', Gender.male),
      for (var i = 0; i < 6; i++) member('f$i', Gender.female),
    ]);
    final result = planner.plan(
      matchTypes: [MatchType.mixedDoubles, MatchType.fixedDoubles],
      pool: pool,
      baselineIds: {'m0', 'm1', 'm2', 'f0', 'f1', 'f2', 'f3', 'f4'},
    );

    expect(result.normal, isNull);
  });

  test('次のラウンドの連続休みを、直近と同じ顔ぶれになることより重く見る', () {
    // m1〜m3 は前回休んだので出場。残り1枠は parent0・parent1・m0 のどれか。
    // m0 を出すと親2人がそろって休み、次のラウンドで片方がまた休む。
    // 親を出すと、直近と同じ顔ぶれになる。
    final pool = PlayerStatsPool(
      [
        member('parent0', Gender.male, excludedPartnerId: 'parent1'),
        member('parent1', Gender.male, excludedPartnerId: 'parent0'),
        member('m0', Gender.male),
        for (var i = 1; i <= 3; i++)
          member('m$i', Gender.male, consecutiveRests: 1),
      ],
      previousMaleSelections: [
        {'m1', 'm2', 'm3', 'parent0'},
        {'m1', 'm2', 'm3', 'parent1'},
      ],
      previousFemaleSelections: [<String>{}, <String>{}],
    );
    final result = planner.plan(
      matchTypes: [MatchType.maleDoubles],
      pool: pool,
      baselineIds: {'m0', 'm1', 'm2', 'm3'},
    );

    final playing = result.normal!.playerIds;
    expect(playing, containsAll(['m1', 'm2', 'm3']));
    expect(playing.intersection({'parent0', 'parent1'}), hasLength(1));
  });

  test('次のラウンドの見積もりは、同時出場制限の2人のどちらを外すかまで考える', () {
    // 混合ダブルス1面（男女2人ずつ）。男5人・女4人なので、どう選んでも
    // 男3人・女2人が休み、次のラウンドでは男1人がまた休む。
    // 今休むのが parent・a・b・partner・f2 のとき、次に parent を入れると
    // 男の枠であふれる1人と、parent と同時に出られない partner の2人がまた休む。
    // parent を外せば、また休むのは parent だけで済む。ほかの選び方と同じなので、
    // 今の選び方を変える必要はない。
    final pool = PlayerStatsPool([
      member('parent', Gender.male, excludedPartnerId: 'partner'),
      member('a', Gender.male, totalMatches: 1),
      member('b', Gender.male, totalMatches: 1),
      member('m0', Gender.male, totalMatches: 1),
      member('m1', Gender.male, totalMatches: 1),
      member('partner', Gender.female,
          excludedPartnerId: 'parent', totalMatches: 1),
      member('f0', Gender.female, totalMatches: 1),
      member('f1', Gender.female, totalMatches: 1),
      member('f2', Gender.female, totalMatches: 1),
    ]);
    final result = planner.plan(
      matchTypes: [MatchType.mixedDoubles],
      pool: pool,
      baselineIds: {'m0', 'm1', 'f0', 'f1'},
    );

    expect(result.normal, isNull);
  });

  test('同じ種目での見積もりが同じなら、種目が変わっても連続休みが出ない方にする', () {
    // 混合ダブルス1面。parent と partner が両方休んでも、同じ種目なら次は
    // 男の枠であふれる parent がまた休むだけで、ほかの選び方と変わらない。
    // ただ自動設定などで次の種目が変わると、parent と partner のどちらかが
    // また休むことになる。partner を出す選び方にする。
    final pool = PlayerStatsPool([
      member('parent', Gender.male, excludedPartnerId: 'partner'),
      for (var i = 0; i < 4; i++) member('m$i', Gender.male),
      member('partner', Gender.female, excludedPartnerId: 'parent'),
      for (var i = 0; i < 2; i++) member('f$i', Gender.female),
    ]);
    final result = planner.plan(
      matchTypes: [MatchType.mixedDoubles],
      pool: pool,
      baselineIds: {'m0', 'm1', 'f0', 'f1'},
      forcedRestIds: {'parent'},
    );

    expect(result.normal!.playerIds, contains('partner'));
  });
}
