import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/team.dart';

import 'alternative_quality.dart';

Player _player(String id) =>
    Player(id: id, name: id, yomigana: id, gender: Gender.male);

Game _game(String a, String b, String c, String d) => Game(
      MatchType.maleDoubles,
      Team(_player(a), _player(b)),
      Team(_player(c), _player(d)),
    );

void main() {
  test('compares declined offers against the played rounds only', () {
    final quality = AlternativeQuality()
      ..addPlayedRound([_game('a', 'b', 'c', 'd')]);
    final normal = [_game('c', 'a', 'd', 'b')];
    final alternative = [_game('b', 'a', 'c', 'e')];
    quality.offer(
      normal: normal,
      alternative: alternative,
      additionalConsecutiveRests: 1,
    );
    quality.addPlayedRound(normal);
    quality.offer(
      normal: normal,
      alternative: alternative,
      additionalConsecutiveRests: 2,
    );
    expect(quality.report(), {
      'offeredNormalNewSameCourtPairs': 0,
      'offeredAlternativeNewSameCourtPairs': 6,
      'offeredNewSameCourtPairsDelta': 6,
      'offeredNormalNewTeammatePairs': 2,
      'offeredAlternativeNewTeammatePairs': 2,
      'offeredNewTeammatePairsDelta': 0,
      'offeredAdditionalRestEvents': 3,
    });
  });
}
