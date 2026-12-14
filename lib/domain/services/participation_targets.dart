import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player.dart';
import '../entities/session.dart';

/// 過去の各回で利用できた枠を分配する。現在の設定で過去の制限を上書きしない。
class ParticipationTargets {
  final appearances = <String, int>{};
  final mixed = <String, double>{};

  void add(Session round, Iterable<Player> resting) {
    final playing = <String, Player>{};
    final regular = <Gender, List<String>>{};
    var mixedSlots = 0;
    for (final game in round.games) {
      if (game.type == MatchType.mixedDoubles) mixedSlots += 2;
      for (final team in [game.teamA, game.teamB]) {
        for (final player in [team.player1, team.player2]) {
          playing[player.id] = player;
          if (game.type != MatchType.fixedDoubles) {
            (regular[player.gender] ??= []).add(player.id);
          }
        }
      }
    }
    for (final ids in regular.values) {
      final share = mixedSlots / ids.length;
      for (final id in ids) {
        mixed[id] = (mixed[id] ?? 0) + share;
      }
    }

    final eligible = {
      ...playing,
      for (final p in resting)
        if (!p.isMustRest && !p.isEarlyDeparture) p.id: p
    };
    // 相互制限の組は2人で1枠を共有する。手動交代で両者が出た回には適用しない。
    final paired = <String>{};
    for (final player in eligible.values) {
      final partner = eligible[player.excludedPartnerId];
      if (partner != null &&
          partner.id != player.id &&
          partner.excludedPartnerId == player.id &&
          !(playing.containsKey(player.id) &&
              playing.containsKey(partner.id))) {
        paired.add(player.id);
      }
    }
    eligible.removeWhere((id, _) =>
        round.childcarePlayerIds.contains(id) &&
        !paired.contains(id) &&
        !playing.containsKey(id));
    if (eligible.isEmpty) return;
    final capped = 2 * playing.length > eligible.length;
    final unrestricted = eligible.length - paired.length;
    final share = capped && unrestricted > 0
        ? (playing.length - paired.length / 2) / unrestricted
        : playing.length / eligible.length;
    for (final id in eligible.keys) {
      final value =
          capped && paired.contains(id) ? 500 : (share * 1000).round();
      appearances[id] = (appearances[id] ?? 0) + value;
    }
  }
}
