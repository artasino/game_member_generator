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

  test('prefers a never-met pair separated by ordinary rests', () {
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
            missedJointAppearances: switch (id) {
              'a' => {'e': 3},
              'e' => {'a': 3},
              _ => const {},
            },
          ),
        ),
    ]);
    final result = RosterVariety.refine(pool, maleDoubles, initial, {});
    expect(result, containsAll(['a', 'e']));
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

  test('同席回数が同じでも、個人平均に対して多い相手を避ける', () {
    final players = [
      for (final id in ['a', 'b', 'c', 'd'])
        PlayerWithStats(
            player: Player(id: id, name: id, yomigana: '', gender: Gender.male),
            stats: PlayerStats(
                totalMatches: 8,
                totalRests: 0,
                typeCounts: {},
                partnerCounts: {},
                opponentCounts: {
                  if (id == 'a') ...{'b': 2, 'c': 2},
                  if (id == 'b') 'a': 2,
                  if (id == 'c') ...{'a': 2, 'd': 8},
                  if (id == 'd') 'c': 8,
                }))
    ];
    final balance = CourtBalance(players);
    expect(balance.excess(players[0], players[1]), greaterThan(0));
    expect(balance.excess(players[0], players[2]), lessThan(0));
    expect(balance.excess(players[2], players[0]),
        balance.excess(players[0], players[2]));
  });
}
