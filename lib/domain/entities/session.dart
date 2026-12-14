import 'game.dart';
import 'player.dart';

class Session {
  final int index;
  final List<Game> games;
  final List<Player> restingPlayers;

  final Set<String> childcarePlayerIds;
  final Set<String> approvedRestIds;

  Session(
    this.index,
    this.games, {
    this.restingPlayers = const [],
    this.childcarePlayerIds = const {},
    this.approvedRestIds = const {},
  });

  Session copyWith(
      {int? index,
      List<Game>? games,
      List<Player>? restingPlayers,
      Set<String>? childcarePlayerIds,
      Set<String>? approvedRestIds}) {
    return Session(
      index ?? this.index,
      games ?? this.games,
      restingPlayers: restingPlayers ?? this.restingPlayers,
      childcarePlayerIds: childcarePlayerIds ?? this.childcarePlayerIds,
      approvedRestIds: approvedRestIds ?? this.approvedRestIds,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'index': index,
      'games': games.map((g) => g.toJson()).toList(),
      if (childcarePlayerIds.isNotEmpty)
        'childcarePlayerIds': childcarePlayerIds.toList(),
      if (approvedRestIds.isNotEmpty)
        'approvedRestIds': approvedRestIds.toList(),
      'restingPlayers': restingPlayers.map((p) => p.toJson()).toList(),
    };
  }

  factory Session.fromJson(Map<String, dynamic> json) {
    return Session(
      json['index'] as int,
      (json['games'] as List)
          .map((g) => Game.fromJson(g as Map<String, dynamic>))
          .toList(),
      childcarePlayerIds:
          (json['childcarePlayerIds'] as List?)?.cast<String>().toSet() ??
              const {},
      approvedRestIds:
          (json['approvedRestIds'] as List?)?.cast<String>().toSet() ??
              const {},
      restingPlayers: (json['restingPlayers'] as List)
          .map((p) => Player.fromJson(p as Map<String, dynamic>))
          .toList(),
    );
  }
}
