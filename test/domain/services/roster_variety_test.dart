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
  test('improves a tied roster when neither individual swap improves it', () {
    const ids = ['a', 'b', 'c', 'd', 'e', 'f'];
    const anchors = {'c', 'd'};
    const original = {'a', 'b', ...anchors};
    const types = [MatchType.maleDoubles];

    int courtCount(String a, String b) {
      if (anchors.contains(a) || anchors.contains(b)) return 4;
      if (original.contains(a) && original.contains(b)) return 1;
      if (!original.contains(a) && !original.contains(b)) return 0;
      return 3;
    }

    final pool = PlayerStatsPool([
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

    expect(RosterVariety.refine(pool, types, original, {'e'}), original);
    expect(RosterVariety.refine(pool, types, original, {'f'}), original);
    expect(RosterVariety.refine(pool, types, original, {}),
        {'e', 'f', ...anchors});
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
