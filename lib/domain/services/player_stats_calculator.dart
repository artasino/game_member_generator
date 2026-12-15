import '../algorithm/group_history.dart';
import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player.dart';
import '../entities/player_stats.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import '../entities/session.dart';
import 'participation_targets.dart';

/// セッション履歴からプレイヤー統計を構築するドメインサービス
class PlayerStatsCalculator {
  PlayerStatsPool buildPool({
    required List<Player> allPlayers,
    required List<Session> sessions,
  }) {
    final accumulator = _StatsAccumulator.initialize(allPlayers);

    _collectLastMatchType(
      allPlayers: allPlayers,
      sessions: sessions,
      accumulator: accumulator,
    );

    final startById = {for (final p in allPlayers) p.id: p.lateArrivalRound};
    final targets = ParticipationTargets();
    final quartets = <String, Map<String, int>>{};
    final nextRound = sessions.isEmpty ? 1 : sessions.last.index + 1;

    for (final (index, session) in sessions.indexed) {
      final recentBonus = GroupHistory.recentBonus(sessions.length - index);
      _collectGameStats(
        session: session,
        accumulator: accumulator,
        recentBonus: recentBonus,
        quartets: quartets,
      );
      final playing = <String, Player>{};
      for (final game in session.games) {
        for (final team in [game.teamA, game.teamB]) {
          for (final player in [team.player1, team.player2]) {
            playing[player.id] = player;
          }
        }
      }
      final playingIds = playing.keys;
      for (final id in playingIds) {
        final counts = accumulator.coAppearances[id];
        if (counts == null) continue;
        for (final other in playingIds) {
          if (other != id) {
            counts.update(other, (n) => n + 1, ifAbsent: () => 1);
          }
        }
      }
      final resting = session.restingPlayers
          .where((p) => (startById[p.id] ?? 1) <= session.index)
          .toList();
      final eligible = {
        for (final player in [...resting, ...playing.values])
          if (player.isActive &&
              !player.isMustRest &&
              !player.isEarlyDeparture &&
              player.hasArrivedBy(session.index) &&
              !session.childcarePlayerIds.contains(player.id) &&
              !session.approvedRestIds.contains(player.id))
            player.id: player,
      }.values.toList();
      final types = session.games.map((game) => game.type).toSet();
      for (final (i, a) in eligible.indexed) {
        if (!types.any((type) => type.isAppropriateFor(a.gender))) continue;
        for (final b in eligible.skip(i + 1)) {
          if (a.gender != b.gender ||
              a.excludedPartnerId == b.id ||
              b.excludedPartnerId == a.id) {
            continue;
          }
          if (playing.containsKey(a.id) && playing.containsKey(b.id)) continue;
          _recordHistory(accumulator.missedJointAppearances, a.id, b.id, 1);
          _recordHistory(accumulator.missedJointAppearances, b.id, a.id, 1);
        }
      }
      _collectRestStats(
        restingPlayers: resting,
        accumulator: accumulator,
        recentBonus: recentBonus,
      );
      targets.add(session, resting);
    }

    _addOlderOpponentWeights(sessions, accumulator.recentOpponents);
    final sessionsSinceLastRest =
        _countSessionsSinceLastRest(allPlayers: allPlayers, sessions: sessions);
    final consecutiveRests =
        _countConsecutiveRests(allPlayers: allPlayers, sessions: sessions);

    final previousMaleSelections = sessions.map((session) {
      return session.games
          .expand((g) => [
                g.teamA.player1,
                g.teamA.player2,
                g.teamB.player1,
                g.teamB.player2
              ])
          .where((p) => p.gender == Gender.male)
          .map((p) => p.id)
          .toSet();
    }).toList();

    final previousFemaleSelections = sessions.map((session) {
      return session.games
          .expand((g) => [
                g.teamA.player1,
                g.teamA.player2,
                g.teamB.player1,
                g.teamB.player2
              ])
          .where((p) => p.gender == Gender.female)
          .map((p) => p.id)
          .toSet();
    }).toList();

    final hadVariableCourtCapacity = {
      for (final gender in Gender.values)
        gender: sessions.any((session) =>
            session.games.map((g) => g.type).hasVariableCourtCapacity(gender)),
    };
    final eligibleNow = allPlayers
        .where((p) =>
            p.isActive &&
            !p.isMustRest &&
            !p.isEarlyDeparture &&
            p.hasArrivedBy(nextRound))
        .toList();

    double coverageDeficit(Player player) {
      var peers = 0;
      var uncovered = 0;
      for (final other in eligibleNow) {
        if (other.id == player.id ||
            other.gender != player.gender ||
            other.excludedPartnerId == player.id ||
            player.excludedPartnerId == other.id) {
          continue;
        }
        peers++;
        if (!(accumulator.partnerCounts[player.id]?.containsKey(other.id) ??
                false) &&
            !(accumulator.opponentCounts[player.id]?.containsKey(other.id) ??
                false)) {
          uncovered++;
        }
      }
      return peers == 0 ? 0 : uncovered / peers;
    }

    final deficitById = {for (final p in eligibleNow) p.id: coverageDeficit(p)};
    final meanDeficit = <Gender, double>{};
    for (final gender in Gender.values) {
      final values = [
        for (final p in eligibleNow)
          if (p.gender == gender) deficitById[p.id]!,
      ];
      meanDeficit[gender] =
          values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;
    }

    final stats = allPlayers
        .map(
          (player) => PlayerWithStats(
            player: player,
            stats: PlayerStats(
              totalMatches: accumulator.totalMatches[player.id] ?? 0,
              expectedAppearancesThousandths:
                  targets.appearances[player.id] ?? 0,
              expectedMixed: targets.mixed[player.id],
              quartetWeights: quartets[player.id] ?? const {},
              awaitingArrival: !player.hasArrivedBy(nextRound),
              firstArrivalRound: player.lateArrivalRound == nextRound,
              totalRests: accumulator.totalRests[player.id] ?? 0,
              typeCounts: accumulator.typeCounts[player.id] ?? {},
              partnerCounts: accumulator.partnerCounts[player.id] ?? {},
              opponentCounts: accumulator.opponentCounts[player.id] ?? {},
              coAppearanceCounts: accumulator.coAppearances[player.id] ?? {},
              missedJointAppearances:
                  accumulator.missedJointAppearances[player.id] ?? const {},
              sameGenderCoverageDeficit:
                  ((deficitById[player.id] ?? 0) - meanDeficit[player.gender]!)
                      .clamp(0.0, 1.0),
              hadVariableCourtCapacity:
                  hadVariableCourtCapacity[player.gender]!,
              recentPartnerWeights: accumulator.recentPartners[player.id] ?? {},
              recentOpponentWeights:
                  accumulator.recentOpponents[player.id] ?? {},
              recentRestTogetherWeights:
                  accumulator.recentCoRests[player.id] ?? {},
              restTogetherCounts:
                  accumulator.restTogetherCounts[player.id] ?? {},
              restedLastTime: sessions.isNotEmpty &&
                  player.hasArrivedBy(sessions.last.index) &&
                  sessions.last.restingPlayers.any((p) => p.id == player.id),
              sessionsSinceLastRest: sessionsSinceLastRest[player.id] ?? 0,
              consecutiveRests: consecutiveRests[player.id] ?? 0,
              lastMatchType: accumulator.lastMatchType[player.id],
            ),
          ),
        )
        .toList(growable: false);

    return PlayerStatsPool(stats,
        previousMaleSelections: previousMaleSelections,
        previousFemaleSelections: previousFemaleSelections);
  }

  // 最近の対戦は、両者が再び同種目に出た回ほど早く重みを下げる。
  void _addOlderOpponentWeights(
      List<Session> sessions, Map<String, Map<String, double>> weights) {
    final shared = <(String, String), int>{};
    for (final (age, round) in sessions.reversed.take(5).indexed) {
      final groups = <MatchType, List<String>>{};
      for (final game in round.games) {
        if (game.type == MatchType.fixedDoubles) continue;
        final left = [game.teamA.player1.id, game.teamA.player2.id];
        final right = [game.teamB.player1.id, game.teamB.player2.id];
        (groups[game.type] ??= []).addAll([...left, ...right]);
        if (age < 2) continue;
        for (final a in left) {
          for (final b in right) {
            final opportunities = shared[(a, b)] ?? 0;
            final bonus = (5 - age) / (10 * (1 + opportunities));
            for (final (id, other) in [(a, b), (b, a)]) {
              final values = weights[id] ??= {};
              values[other] = (values[other] ?? 0) + bonus;
            }
          }
        }
      }
      for (final ids in groups.values) {
        for (final a in ids) {
          for (final b in ids) {
            if (a != b) shared[(a, b)] = (shared[(a, b)] ?? 0) + 1;
          }
        }
      }
    }
  }

  void _collectLastMatchType({
    required List<Player> allPlayers,
    required List<Session> sessions,
    required _StatsAccumulator accumulator,
  }) {
    for (final player in allPlayers) {
      MatchType? foundType;
      for (final session in sessions.reversed) {
        for (final game in session.games) {
          final isPlaying = game.teamA.player1.id == player.id ||
              game.teamA.player2.id == player.id ||
              game.teamB.player1.id == player.id ||
              game.teamB.player2.id == player.id;
          if (isPlaying) {
            foundType = game.type;
            break;
          }
        }
        if (foundType != null) {
          break;
        }
      }
      accumulator.lastMatchType[player.id] = foundType;
    }
  }

  void _collectGameStats({
    required Session session,
    required _StatsAccumulator accumulator,
    required int recentBonus,
    required Map<String, Map<String, int>> quartets,
  }) {
    for (final game in session.games) {
      final teamA = [game.teamA.player1, game.teamA.player2];
      final teamB = [game.teamB.player1, game.teamB.player2];

      final ids = [...teamA, ...teamB].map((p) => p.id).toList();
      final key = GroupHistory.key(ids);
      for (final id in ids) {
        _recordHistory(quartets, id, key, 1 + recentBonus);
      }
      for (final (team, opponents) in [(teamA, teamB), (teamB, teamA)]) {
        for (final (index, player) in team.indexed) {
          _recordPlayerInGame(
            player: player,
            partner: team[1 - index],
            opponents: opponents,
            type: game.type,
            accumulator: accumulator,
            recentBonus: recentBonus,
          );
        }
      }
    }
  }

  void _recordPlayerInGame({
    required Player player,
    required Player partner,
    required List<Player> opponents,
    required MatchType type,
    required _StatsAccumulator accumulator,
    required int recentBonus,
  }) {
    final playerId = player.id;

    if (!accumulator.typeCounts.containsKey(playerId)) {
      return;
    }

    accumulator.totalMatches[playerId] =
        (accumulator.totalMatches[playerId] ?? 0) + 1;
    accumulator.typeCounts[playerId]![type] =
        (accumulator.typeCounts[playerId]![type] ?? 0) + 1;

    accumulator.partnerCounts[playerId]![partner.id] =
        (accumulator.partnerCounts[playerId]![partner.id] ?? 0) + 1;

    _recordHistory(
        accumulator.recentPartners, playerId, partner.id, recentBonus);
    for (final opponent in opponents) {
      if (recentBonus > 0) {
        final values = accumulator.recentOpponents[playerId] ??= {};
        values[opponent.id] = (values[opponent.id] ?? 0) + recentBonus;
      }
      accumulator.opponentCounts[playerId]![opponent.id] =
          (accumulator.opponentCounts[playerId]![opponent.id] ?? 0) + 1;
    }
  }

  void _collectRestStats({
    required List<Player> restingPlayers,
    required _StatsAccumulator accumulator,
    required int recentBonus,
  }) {
    for (int i = 0; i < restingPlayers.length; i++) {
      final p1 = restingPlayers[i];
      if (!accumulator.totalRests.containsKey(p1.id)) continue;

      accumulator.totalRests[p1.id] = (accumulator.totalRests[p1.id] ?? 0) + 1;

      for (int j = i + 1; j < restingPlayers.length; j++) {
        final p2 = restingPlayers[j];
        if (!accumulator.totalRests.containsKey(p2.id)) continue;

        _recordHistory(accumulator.recentCoRests, p1.id, p2.id, recentBonus);
        _recordHistory(accumulator.recentCoRests, p2.id, p1.id, recentBonus);
        accumulator.restTogetherCounts[p1.id]![p2.id] =
            (accumulator.restTogetherCounts[p1.id]![p2.id] ?? 0) + 1;
        accumulator.restTogetherCounts[p2.id]![p1.id] =
            (accumulator.restTogetherCounts[p2.id]![p1.id] ?? 0) + 1;
      }
    }
  }

  Map<String, int> _countSessionsSinceLastRest({
    required List<Player> allPlayers,
    required List<Session> sessions,
  }) {
    final result = <String, int>{};

    for (final player in allPlayers) {
      var count = 0;
      for (final session in sessions.reversed) {
        if (!player.hasArrivedBy(session.index)) break;
        final rested = session.restingPlayers.any((p) => p.id == player.id);
        if (rested) {
          break;
        }
        count++;
      }
      result[player.id] = count;
    }

    return result;
  }

  Map<String, int> _countConsecutiveRests({
    required List<Player> allPlayers,
    required List<Session> sessions,
  }) {
    final result = <String, int>{};

    for (final player in allPlayers) {
      var count = 0;
      for (final session in sessions.reversed) {
        if (!player.hasArrivedBy(session.index)) break;
        final rested = session.restingPlayers.any((p) => p.id == player.id);
        if (!rested) {
          break;
        }
        count++;
      }
      result[player.id] = count;
    }

    return result;
  }
}

void _recordHistory(
  Map<String, Map<String, int>> history,
  String playerId,
  String key,
  int weight,
) {
  if (weight == 0) return;
  final values = history.putIfAbsent(playerId, () => {});
  values.update(key, (value) => value + weight, ifAbsent: () => weight);
}

class _StatsAccumulator {
  final missedJointAppearances = <String, Map<String, int>>{};
  final coAppearances = <String, Map<String, int>>{};
  final recentPartners = <String, Map<String, int>>{};
  final recentOpponents = <String, Map<String, double>>{};
  final recentCoRests = <String, Map<String, int>>{};

  final Map<String, int> totalMatches;
  final Map<String, int> totalRests;
  final Map<String, Map<MatchType, int>> typeCounts;
  final Map<String, Map<String, int>> partnerCounts;
  final Map<String, Map<String, int>> opponentCounts;
  final Map<String, Map<String, int>> restTogetherCounts;
  final Map<String, MatchType?> lastMatchType;

  _StatsAccumulator({
    required this.totalMatches,
    required this.totalRests,
    required this.typeCounts,
    required this.partnerCounts,
    required this.opponentCounts,
    required this.restTogetherCounts,
    required this.lastMatchType,
  });

  factory _StatsAccumulator.initialize(List<Player> players) {
    final totalMatches = <String, int>{};
    final totalRests = <String, int>{};
    final typeCounts = <String, Map<MatchType, int>>{};
    final partnerCounts = <String, Map<String, int>>{};
    final opponentCounts = <String, Map<String, int>>{};
    final restTogetherCounts = <String, Map<String, int>>{};
    final lastMatchType = <String, MatchType?>{};

    for (final player in players) {
      totalMatches[player.id] = 0;
      totalRests[player.id] = 0;
      typeCounts[player.id] = {};
      partnerCounts[player.id] = {};
      opponentCounts[player.id] = {};
      restTogetherCounts[player.id] = {};
      lastMatchType[player.id] = null;
    }

    return _StatsAccumulator(
      totalMatches: totalMatches,
      totalRests: totalRests,
      typeCounts: typeCounts,
      partnerCounts: partnerCounts,
      opponentCounts: opponentCounts,
      restTogetherCounts: restTogetherCounts,
      lastMatchType: lastMatchType,
    )..coAppearances.addEntries(players.map((p) => MapEntry(p.id, {})));
  }
}
