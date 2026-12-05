import 'dart:convert';

import 'gender.dart';
import 'match_type.dart';
import 'player.dart';
import 'team.dart';

class Game {
  final MatchType type;
  final Team teamA;
  final Team teamB;

  Game(this.type, this.teamA, this.teamB);

  /// Encodes IDs in sorted order, independently of teams and court number.
  static String rosterKey(List<String> playerIds) =>
      jsonEncode([...playerIds]..sort());

  Game swapPlayers(Player first, Player second) {
    final nextTeamA = teamA.swapPlayers(first, second);
    final nextTeamB = teamB.swapPlayers(first, second);
    final currentComposition = (_maleCount(teamA), _maleCount(teamB));
    final nextComposition = (_maleCount(nextTeamA), _maleCount(nextTeamB));

    // Preserve a deliberately selected FD when the team composition is intact.
    final nextType = nextComposition == currentComposition
        ? type
        : switch (nextComposition) {
            (2, 2) => MatchType.maleDoubles,
            (0, 0) => MatchType.femaleDoubles,
            (1, 1) => MatchType.mixedDoubles,
            _ => MatchType.fixedDoubles,
          };
    return Game(nextType, nextTeamA, nextTeamB);
  }

  static int _maleCount(Team team) =>
      [team.player1, team.player2].where((p) => p.gender == Gender.male).length;

  Map<String, dynamic> toJson() {
    return {
      'type': type.index,
      'teamA': teamA.toJson(),
      'teamB': teamB.toJson(),
    };
  }

  factory Game.fromJson(Map<String, dynamic> json) {
    return Game(
      MatchType.values[json['type'] as int],
      Team.fromJson(json['teamA'] as Map<String, dynamic>),
      Team.fromJson(json['teamB'] as Map<String, dynamic>),
    );
  }
}
