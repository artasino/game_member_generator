import '../entities/game.dart';
import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player.dart';

/// Hard constraints for generated rounds. Manual swaps have their own rules.
class AutomaticMatchConstraints {
  static String? rosterError(Iterable<Player> players, int courtCount) {
    final ids = <String>{};
    final excludedIds = <String>{};
    for (final player in players) {
      if (!ids.add(player.id)) return '同じ選手を複数回割り当てることはできません。';
      final excluded = player.excludedPartnerId;
      if (excludedIds.contains(player.id) ||
          (excluded != null &&
              excluded != player.id &&
              ids.contains(excluded))) {
        return '同時出場制限のある選手を同じラウンドに割り当てることはできません。';
      }
      if (excluded != null && excluded != player.id) excludedIds.add(excluded);
    }
    if (ids.length != courtCount * 4) return 'コートに必要な人数がそろっていません。';
    return null;
  }

  static String? fixedPartnerId(Player player, MatchType type) =>
      switch (type) {
        MatchType.maleDoubles ||
        MatchType.femaleDoubles =>
          player.sameGenderPartnerId,
        MatchType.mixedDoubles => player.mixedPartnerId,
        MatchType.fixedDoubles => null,
      };

  static bool isFixedPair(Player a, Player b, MatchType type) =>
      a.id != b.id &&
      ((a.gender != b.gender) == (type == MatchType.mixedDoubles)) &&
      fixedPartnerId(a, type) == b.id &&
      fixedPartnerId(b, type) == a.id;

  static bool acceptsTeam(MatchType type, Player a, Player b) => switch (type) {
        MatchType.maleDoubles =>
          a.gender == Gender.male && b.gender == Gender.male,
        MatchType.femaleDoubles =>
          a.gender == Gender.female && b.gender == Gender.female,
        MatchType.mixedDoubles => a.gender != b.gender,
        MatchType.fixedDoubles => true,
      };

  static String? assignmentError({
    required List<Game> games,
    required List<MatchType> types,
    required Map<String, Player> eligible,
  }) {
    if (games.length != types.length) return '指定した面数で試合を作成できませんでした。';

    final assignments = <String, (Player, MatchType, String)>{};
    final players = <Player>[];
    for (var i = 0; i < games.length; i++) {
      final game = games[i];
      final type = types[i];
      if (game.type != type) return '指定した試合形式で試合を作成できませんでした。';
      for (final team in [game.teamA, game.teamB]) {
        final a = eligible[team.player1.id];
        final b = eligible[team.player2.id];
        if (a == null || b == null) return '出場できない選手が割り当てられています。';
        if (!acceptsTeam(type, a, b)) return '試合形式の条件を満たしていないペアがあります。';
        players.addAll([a, b]);
        assignments[a.id] = (a, type, b.id);
        assignments[b.id] = (b, type, a.id);
      }
    }

    final error = rosterError(players, types.length);
    if (error != null) return error;
    for (final (player, type, teammateId) in assignments.values) {
      final partner = assignments[fixedPartnerId(player, type)];
      if (partner != null &&
          partner.$2 == type &&
          partner.$1.id != teammateId &&
          isFixedPair(player, partner.$1, type)) {
        return '同じ種目に出場する固定ペアが組めていません。';
      }
    }
    return null;
  }
}
