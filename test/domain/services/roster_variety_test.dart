import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/services/roster_variety.dart';
import 'package:game_member_generator/domain/services/court_balance.dart';

void main() {
  const maleDoubles = [MatchType.maleDoubles];
  const initial = {'a', 'b', 'c', 'd'};

  PlayerStatsPool makePool(
    List<String> ids, {
    Map<String, String> exclusions = const {},
    Map<String, String> fixedPartners = const {},
  }) =>
      PlayerStatsPool([
        for (final id in ids)
          PlayerWithStats(
            player: Player(
              id: id,
              name: id,
              yomigana: id,
              gender: Gender.male,
              excludedPartnerId: exclusions[id],
              sameGenderPartnerId: fixedPartners[id],
            ),
            stats: PlayerStats(
              totalMatches: 8,
              totalRests: 0,
              typeCounts: const {},
              partnerCounts: const {},
              opponentCounts: {
                for (final other in ids)
                  if (id != other &&
                      initial.contains(id) &&
                      initial.contains(other))
                    other: 5,
              },
            ),
          ),
      ]);

  test('同じ出場優先度なら初同席の相手が少ない人を優先する', () {
    final pool = PlayerStatsPool([
      for (final id in ['a', 'b', 'c', 'd', 'e'])
        PlayerWithStats(
          player: Player(id: id, name: id, yomigana: id, gender: Gender.male),
          stats: PlayerStats(
            totalMatches: 4,
            totalRests: 1,
            typeCounts: const {},
            partnerCounts: const {},
            opponentCounts: const {},
            sameGenderCoverageDeficit: id == 'e' ? 0.25 : 0,
          ),
        ),
    ]);
    final result = RosterVariety.refine(pool, maleDoubles, initial, {});
    expect(result, contains('e'));
  });

  test('keeps improving through multiple bounded passes', () {
    final pool = makePool(['a', 'b', 'c', 'd', 'e', 'f']);

    Set<String> refine(int passes) =>
        RosterVariety.refine(pool, maleDoubles, initial, {}, maxPasses: passes);

    expect(refine(0), initial);
    expect(refine(1).intersection(initial), hasLength(3));
    expect(refine(2).intersection(initial), hasLength(2));
    expect(refine(3), refine(2));
  });

  test('allows a dormant fixed link but preserves existing fixed pairs', () {
    final pool = makePool(
      ['a', 'b', 'c', 'd', 'e', 'f'],
      fixedPartners: {'a': 'b', 'b': 'a', 'e': 'f', 'f': 'e'},
    );

    final result = RosterVariety.refine(pool, maleDoubles, initial, {});
    expect(result, containsAll(['a', 'b']));
    expect(result.intersection({'e', 'f'}), hasLength(1));
  });

  test('allows an exclusion-linked player only if their counterpart rests', () {
    final pool = makePool(
      ['a', 'b', 'c', 'd', 'e'],
      exclusions: {'a': 'e'},
    );

    expect(RosterVariety.refine(pool, maleDoubles, initial, {}),
        {'e', 'b', 'c', 'd'});
    expect(RosterVariety.refine(pool, maleDoubles, initial, {'e'}), initial);
  });

  const anchors = {'c', 'd'};

  PlayerStatsPool makeDoubleSwapPool(List<String> ids) {
    int courtCount(String a, String b) {
      if (anchors.contains(a) || anchors.contains(b)) return 4;
      if (initial.contains(a) && initial.contains(b)) return 1;
      if (!initial.contains(a) && !initial.contains(b)) return 0;
      return 3;
    }

    return PlayerStatsPool([
      for (final id in ids)
        PlayerWithStats(
          player: Player(id: id, name: id, yomigana: id, gender: Gender.male),
          stats: PlayerStats(
            totalMatches: 8,
            totalRests: 0,
            typeCounts: const {},
            partnerCounts: const {},
            opponentCounts: {
              for (final other in ids)
                if (id != other) other: courtCount(id, other),
            },
            consecutiveRests: anchors.contains(id) ? 1 : 0,
          ),
        ),
    ]);
  }

  test('improves a tied roster when neither individual swap improves it', () {
    final pool = makeDoubleSwapPool(['a', 'b', 'c', 'd', 'e', 'f']);
    expect(RosterVariety.refine(pool, maleDoubles, initial, {'e'}), initial);
    expect(RosterVariety.refine(pool, maleDoubles, initial, {'f'}), initial);
    expect(RosterVariety.refine(pool, maleDoubles, initial, {}),
        {'e', 'f', ...anchors});
  });

  test('samples capped double swaps independently of registration order', () {
    final ids = [...initial, for (var i = 0; i < 64; i++) 'bench$i'];

    Set<String> refine(List<String> order) => RosterVariety.refine(
        makeDoubleSwapPool(order), maleDoubles, initial, {},
        maxPasses: 1);

    final refined = refine(ids);
    expect(refined.intersection(initial), anchors);
    expect(refine(ids.reversed.toList()), refined);
  });

  test('初同席の補正は同性の未同席相手だけに対称に適用する', () {
    PlayerWithStats player(String id, Gender gender, double deficit) =>
        PlayerWithStats(
          player: Player(id: id, name: id, yomigana: '', gender: gender),
          stats: PlayerStats(
              totalMatches: 2,
              totalRests: 0,
              typeCounts: {},
              partnerCounts: {'p': 1},
              opponentCounts: {'q': 2},
              sameGenderCoverageDeficit: deficit),
        );
    final a = player('a', Gender.female, 0.2);
    final b = player('b', Gender.female, 0.1);
    final m = player('m', Gender.male, 0.3);
    final p = player('p', Gender.female, 0.2);
    final costs = RosterPairCosts([a, b, m, p]);
    expect(costs.cost([a, m, b]), closeTo(-1.2, 1e-9));
    expect(costs.cost([a, p]), 0.75);
    expect(costs.cost([a, b]), closeTo(-1.2, 1e-9));
    expect(CourtBalance.value(a, b), closeTo(2.2, 1e-9));
    expect(CourtBalance.value(b, a), CourtBalance.value(a, b));
    expect(CourtBalance.costOfPair(a, b), closeTo(-4.8, 1e-9));
    expect(CourtBalance.value(a, player('m', Gender.male, 0.3)), 1);
    expect(CourtBalance.value(a, player('p', Gender.female, 0.2)), 1 / 4);
    expect(CourtBalance.value(a, player('q', Gender.female, 0.2)), 1 / 9);
  });
}
