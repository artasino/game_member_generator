import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/match_rotation_service.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

void main() {
  final players = List.generate(
    8,
    (i) => Player(id: '$i', name: 'P$i', yomigana: '', gender: Gender.male),
  );
  Game game(int a, int b, int c, int d) => Game(
        MatchType.maleDoubles,
        Team(players[a], players[b]),
        Team(players[c], players[d]),
      );

  final current = [game(0, 2, 1, 3), game(4, 6, 5, 7)];
  final redistributed = [game(0, 5, 1, 4), game(2, 7, 3, 6)];
  final pool = PlayerStatsCalculator().buildPool(
    allPlayers: players,
    sessions: [
      Session(1, [game(0, 1, 2, 3), game(4, 5, 6, 7)]),
      Session(2, [
        game(0, 4, 2, 6)
      ], restingPlayers: [
        players[1],
        players[3],
        players[5],
        players[7],
      ]),
    ],
  );

  test('accepts better court balance with fresh teammates', () {
    expect(
      MatchRotationService.improvesPlacement(current, redistributed, pool),
      isTrue,
    );
  });

  test('rejects worse court balance with equally fresh teammates', () {
    expect(
      MatchRotationService.improvesPlacement(redistributed, current, pool),
      isFalse,
    );
  });

  test('rejects repeated teammates within the more balanced courts', () {
    final repeated = [game(0, 4, 1, 5), game(2, 6, 3, 7)];
    expect(
      MatchRotationService.improvesPlacement(current, repeated, pool),
      isFalse,
    );
  });
}
