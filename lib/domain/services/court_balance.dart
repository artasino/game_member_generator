import '../entities/game.dart';
import '../entities/player_with_stats.dart';

/// 個人ごとの平均から見た同席回数の偏り。未経験の相手は0回に含める。
class CourtBalance {
  final List<PlayerWithStats> _players;
  final _means = <(String, bool), double>{};

  CourtBalance(this._players);

  double _mean(PlayerWithStats player, bool sameGender) =>
      _means.putIfAbsent((player.id, sameGender), () {
        var total = 0;
        var count = 0;
        for (final other in _players) {
          if (other.id == player.id ||
              (player.player.gender == other.player.gender) != sameGender ||
              player.player.excludedPartnerId == other.id ||
              other.player.excludedPartnerId == player.id) {
            continue;
          }
          total += player.stats.courtCount(other.id);
          count++;
        }
        return count == 0 ? 0 : total / count;
      });

  // 正なら通常より多い。極端な履歴が他の条件を圧倒しないようにする。
  double excess(PlayerWithStats a, PlayerWithStats b) {
    final same = a.player.gender == b.player.gender;
    final expected = (_mean(a, same) + _mean(b, same)) / 2;
    final difference = a.stats.courtCount(b.id) - expected;
    return difference / (1 + difference.abs());
  }

  double rosterCost(List<PlayerWithStats> players) {
    var total = 0.0;
    for (var i = 0; i < players.length; i++) {
      final a = players[i];
      for (var j = i + 1; j < players.length; j++) {
        final b = players[j];
        if (a.player.gender == b.player.gender) total += excess(a, b);
      }
    }
    return total;
  }

  double cost(Iterable<Game> games, Map<String, PlayerWithStats> byId) {
    var total = 0.0;
    for (final game in games) {
      final players = [
        for (final team in [game.teamA, game.teamB]) ...[
          byId[team.player1.id]!,
          byId[team.player2.id]!
        ],
      ];
      for (var i = 0; i < players.length; i++) {
        final a = players[i];
        for (final b in players.skip(i + 1)) {
          total += (a.player.gender == b.player.gender ? 2 : 1) * excess(a, b);
        }
      }
    }
    return total;
  }
}
