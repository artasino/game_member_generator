import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/match_alternative.dart';

void main() {
  test('前に組んだペアの重なりは、組んだ回数の合計で数え、固定ペアは数えない', () {
    final players = [
      Player(
        id: 'a',
        name: 'A',
        yomigana: '',
        gender: Gender.male,
        mixedPartnerId: 'b',
      ),
      Player(
        id: 'b',
        name: 'B',
        yomigana: '',
        gender: Gender.female,
        mixedPartnerId: 'a',
      ),
      Player(id: 'c', name: 'C', yomigana: '', gender: Gender.male),
      Player(id: 'd', name: 'D', yomigana: '', gender: Gender.female),
    ];
    // a-b は固定ペアで5回、c-d は3回、a-d は1回組んでいる。
    const partners = {
      'a': {'b': 5, 'd': 1},
      'b': {'a': 5},
      'c': {'d': 3},
      'd': {'c': 3, 'a': 1},
    };
    final pool = PlayerStatsPool([
      for (final player in players)
        PlayerWithStats(
          player: player,
          stats: PlayerStats(
            totalMatches: 0,
            totalRests: 0,
            typeCounts: const {},
            partnerCounts: partners[player.id]!,
            opponentCounts: const {},
          ),
        ),
    ]);
    Game game(int a, int b, int c, int d) => Game(
          MatchType.mixedDoubles,
          Team(players[a], players[b]),
          Team(players[c], players[d]),
        );

    expect(partnerRepeatCount([game(0, 1, 2, 3)], pool), 3);
    expect(partnerRepeatCount([game(0, 3, 2, 1)], pool), 1);
    expect(minimumPartnerRepeatReduction, 2);
  });
}
