import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';

/// 同じ出場優先度の選手間で、同じコートに入る相手の幅を広げる。
class RosterVariety {
  static Set<String> refine(PlayerStatsPool pool, List<MatchType> types,
      Set<String> selected, Set<String> forcedRest) {
    final available = pool.active.arrived
        .filterAvailable()
        .all
        .where((p) => !forcedRest.contains(p.id))
        .toList();
    if (available.length <= selected.length ||
        !available.any((p) => p.stats.totalMatches > 0)) {
      return selected;
    }
    final playing = available.where((p) => selected.contains(p.id)).toList();
    final bench = available.where((p) => !selected.contains(p.id)).toList();
    final linked = <String>{};
    for (final p in available) {
      for (final id in [
        p.player.excludedPartnerId,
        p.player.sameGenderPartnerId,
        p.player.mixedPartnerId
      ]) {
        if (id != null) linked.addAll([p.id, id]);
      }
    }
    final mixed = types.contains(MatchType.mixedDoubles) ||
        types.contains(MatchType.fixedDoubles);
    final needs = <String, double>{};
    double need(PlayerWithStats a) => needs.putIfAbsent(a.id, () {
          var total = 0.0;
          var peers = 0;
          for (final b in available) {
            if (a.id == b.id ||
                a.player.gender != b.player.gender ||
                a.player.excludedPartnerId == b.id ||
                b.player.excludedPartnerId == a.id) {
              continue;
            }
            total += a.stats.courtNovelty(b.id);
            peers++;
          }
          return peers == 0 ? 0 : total / peers;
        });
    double potential(PlayerWithStats a, PlayerWithStats b) {
      final same = a.player.gender == b.player.gender;
      if (!same && !mixed) return 0;
      return (same ? 2 : 1) *
          a.stats.courtNovelty(b.id) *
          (1 + need(a) + need(b));
    }

    var gain = 1e-9;
    var best = selected;
    for (final a in playing) {
      if (linked.contains(a.id)) continue;
      for (final b in bench) {
        if (linked.contains(b.id) ||
            a.player.gender != b.player.gender ||
            a.stats.firstArrivalRound != b.stats.firstArrivalRound ||
            a.stats.consecutiveRests != b.stats.consecutiveRests ||
            a.stats.appearanceBalance != b.stats.appearanceBalance) {
          continue;
        }
        var delta = 0.0;
        for (final other in playing) {
          if (other.id == a.id) continue;
          delta += potential(b, other) - potential(a, other);
        }
        if (delta > gain) {
          best = {...selected}
            ..remove(a.id)
            ..add(b.id);
          gain = delta;
        }
      }
    }
    return best;
  }
}
