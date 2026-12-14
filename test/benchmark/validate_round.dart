import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';

/// Checks the generated round against the roster and requested court types.
void validateRound(
    Session session, List<Player> roster, List<MatchType> types) {
  final round = 'round ${session.index}';
  final expected = {
    for (final player in roster)
      if (player.isActive && player.hasArrivedBy(session.index))
        player.id: player,
  };
  final played = <String, ({MatchType type, String teammate})>{};
  expect(session.games.map((game) => game.type), orderedEquals(types),
      reason: '$round court types');

  for (final game in session.games) {
    for (final team in [game.teamA, game.teamB]) {
      for (final (id, teammate) in [
        (team.player1.id, team.player2.id),
        (team.player2.id, team.player1.id),
      ]) {
        expect(played.containsKey(id), isFalse,
            reason: '$round duplicated $id');
        expect(expected.containsKey(id), isTrue,
            reason: '$round unexpected participant $id');
        final player = expected[id]!;
        expect(
          player.isMustRest ||
              player.isEarlyDeparture ||
              session.childcarePlayerIds.contains(id),
          isFalse,
          reason: '$round forced rest for $id',
        );
        played[id] = (type: game.type, teammate: teammate);
      }

      final first = expected[team.player1.id]!.gender;
      final second = expected[team.player2.id]!.gender;
      final valid = switch (game.type) {
        MatchType.maleDoubles => first == Gender.male && second == Gender.male,
        MatchType.femaleDoubles =>
          first == Gender.female && second == Gender.female,
        MatchType.mixedDoubles => first != second,
        MatchType.fixedDoubles => true,
      };
      expect(valid, isTrue, reason: '$round team composition for ${game.type}');
    }
  }

  final resting = session.restingPlayers.map((player) => player.id).toList();
  expect([...played.keys, ...resting], unorderedEquals(expected.keys),
      reason: '$round attendance partition');
  expect(resting, containsAll(session.childcarePlayerIds),
      reason: '$round childcare duty');

  final mixedCapacity =
      types.where((t) => t == MatchType.mixedDoubles).length * 4;
  final mixedPairedPlayers = played.entries.where((entry) {
    final player = expected[entry.key]!;
    return entry.value.type == MatchType.mixedDoubles &&
        player.mixedPartnerId == entry.value.teammate &&
        expected[entry.value.teammate]?.mixedPartnerId == player.id;
  }).length;

  for (final entry in played.entries) {
    final player = expected[entry.key]!;
    final placement = entry.value;
    expect(played.containsKey(player.excludedPartnerId), isFalse,
        reason: '$round simultaneous restriction for ${player.id}');
    if (placement.type == MatchType.maleDoubles ||
        placement.type == MatchType.femaleDoubles) {
      final partner = expected[player.sameGenderPartnerId];
      if (partner?.sameGenderPartnerId == player.id &&
          played[partner!.id]?.type == placement.type) {
        expect(placement.teammate, partner.id,
            reason: '$round same-gender fixed pair for ${player.id}');
      }
    }
    if (placement.type == MatchType.mixedDoubles) {
      final partner = expected[player.mixedPartnerId];
      if (partner?.mixedPartnerId == player.id &&
          partner!.gender != player.gender &&
          played.containsKey(partner.id)) {
        if (played[partner.id]?.type == MatchType.mixedDoubles ||
            mixedPairedPlayers < mixedCapacity) {
          expect(placement.teammate, partner.id,
              reason: '$round mixed fixed pair for ${player.id}');
        }
      }
    }
  }
}
