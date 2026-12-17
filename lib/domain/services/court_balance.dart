import '../entities/game.dart';
import '../entities/player_with_stats.dart';

import '../algorithm/penalty_weights.dart';

/// 出場候補では価値を最大化し、配置ではその補数を最小化する。
abstract final class CourtBalance {
  static double novelty(int count) => 1 / ((1 + count) * (1 + count));

  static double weight(PlayerWithStats a, PlayerWithStats b) =>
      a.player.gender == b.player.gender ? PenaltyWeights.sameGenderFactor : 1;

  static double value(PlayerWithStats a, PlayerWithStats b) {
    final count = a.stats.courtCount(b.id);
    if (count != 0 || a.player.gender != b.player.gender) return novelty(count);
    // 同性の平均到達率に満たない分だけ、初同席の価値を増やす。
    return 1 +
        PenaltyWeights.coverageFactor *
            (a.stats.sameGenderCoverageDeficit +
                b.stats.sameGenderCoverageDeficit);
  }

  static double costOfPair(PlayerWithStats a, PlayerWithStats b) =>
      weight(a, b) * (1 - value(a, b));

  static double cost(Iterable<Game> games, Map<String, PlayerWithStats> byId) {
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
          total += costOfPair(a, b);
        }
      }
    }
    return total;
  }
}

/// 同じ休憩候補の探索で繰り返し比較する同性の同席コスト。
class RosterPairCosts {
  final List<PlayerWithStats> _players;
  RosterPairCosts(this._players);

  // 比較に使う選手の行だけ用意し、履歴の参照を各組につき一度にする。
  final _rows = <String, Map<String, double>>{};

  double cost(List<PlayerWithStats> selected) {
    var total = 0.0;
    for (var i = 0; i + 1 < selected.length; i++) {
      final a = selected[i];
      final row = _rows[a.id] ??= {
        for (final b in _players)
          if (a.player.gender == b.player.gender && a.id != b.id)
            b.id: 1 - CourtBalance.value(a, b),
      };
      for (var j = i + 1; j < selected.length; j++) {
        total += row[selected[j].id] ?? 0;
      }
    }
    return total;
  }
}
