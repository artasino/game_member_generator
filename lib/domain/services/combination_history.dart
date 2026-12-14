import '../entities/player.dart';
import '../entities/session.dart';

typedef CombinationCounts = ({int pairs, int courts});

class CombinationHistory {
  final List<Player> players;
  final Map<(String, String), CombinationCounts> _counts;

  CombinationHistory._(this.players, this._counts);

  factory CombinationHistory(
    Iterable<Session> sessions,
    Iterable<Player> roster,
  ) {
    final players = <String, Player>{};
    final counts = <(String, String), CombinationCounts>{};
    for (final session in sessions) {
      for (final player in session.restingPlayers) {
        players[player.id] = player;
      }
      for (final game in session.games) {
        final teammates = {
          _key(game.teamA.player1.id, game.teamA.player2.id),
          _key(game.teamB.player1.id, game.teamB.player2.id),
        };
        final court = {
          for (final player in [
            game.teamA.player1,
            game.teamA.player2,
            game.teamB.player1,
            game.teamB.player2,
          ])
            player.id: player,
        };
        players.addAll(court);
        final ids = court.keys.toList();
        for (var i = 0; i < ids.length; i++) {
          for (var j = i + 1; j < ids.length; j++) {
            final key = _key(ids[i], ids[j]);
            final previous = counts[key] ?? (pairs: 0, courts: 0);
            counts[key] = (
              pairs: previous.pairs + (teammates.contains(key) ? 1 : 0),
              courts: previous.courts + 1,
            );
          }
        }
      }
    }
    for (final player in roster) {
      if (player.isActive || players.containsKey(player.id)) {
        players[player.id] = player;
      }
    }
    return CombinationHistory._(
      List.unmodifiable(players.values.toList()
        ..sort((a, b) {
          final name = a.name.compareTo(b.name);
          return name == 0 ? a.id.compareTo(b.id) : name;
        })),
      counts,
    );
  }

  CombinationCounts between(String first, String second) =>
      _counts[_key(first, second)] ?? (pairs: 0, courts: 0);

  static (String, String) _key(String first, String second) =>
      first.compareTo(second) < 0 ? (first, second) : (second, first);
}
