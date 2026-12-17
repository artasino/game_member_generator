import 'dart:math';

import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';

/// Measures completed rounds independently of the generation score.
class RoundQuality {
  final _constrainedExpected = <String, double>{};
  final _constrainedAppearances = <String, int>{};
  final _expected = <String, double>{};
  final _appearances = <String, int>{};
  final _genders = <String, Gender>{};
  final _restStreaks = <String, int>{};
  final _lastTypes = <String, MatchType>{};
  final _expectedMixed = <String, double>{};
  final _regular = <String, int>{};
  final _actualMixed = <String, int>{};
  final _fixedMixedIds = <String>{};
  final _teammateCoverage = _PeerSlotCoverage();
  final _opponentCoverage = _PeerSlotCoverage();
  final _teammates = <(String, String)>{};
  final _opponentCounts = <(String, String), int>{};
  final _nonfixedTeammateCounts = <(String, String), int>{};
  var _lastNonfixedTeammates = <(String, String)>{};
  var _lastOpponents = <(String, String)>{};
  final _sameCourtPairs = {
    for (final group in ['male', 'female', 'cross'])
      group: <(String, String), int>{},
  };
  final _firstSameCourtRound = <(String, String), int>{};
  final _sameGenderSlots = <String, int>{};
  final _checkpoints = <String, double>{};
  final _roundIndices = <int>[];
  final _previousPeers = <String, Set<String>>{};
  final _overlapCounts = List<int>.filled(4, 0);
  final _quartets = <String>{};
  final _twoRoundsAgo = <Gender, Set<String>>{};
  final _alternatingRepeats = <Gender, int>{};
  final _lastGenderRosters = <Gender, Set<String>>{};

  int _rounds = 0;
  int _consecutiveRestEvents = 0;
  int _restFloor = 0;
  final _waitsIncludingChildcare = <String, int>{};
  int _consecutiveWaitsIncludingChildcare = 0;
  int _longestWaitIncludingChildcare = 0;
  final _coverageHistory = <String, ({double total, int rounds})>{};
  int _maxRestStreak = 0;
  int _repeatedQuartets = 0;
  int _mixedFixedPairSuccesses = 0;
  int _mixedFixedPairOpportunities = 0;
  int _consecutiveSameType = 0;
  int _sameGenderRosterRepeats = 0;
  int _consecutiveNonfixedTeammateRepeats = 0;
  int _consecutiveOpponentRepeats = 0;

  void add(Session session, List<Player> roster) {
    final followsPreviousRound =
        _roundIndices.isNotEmpty && _roundIndices.last + 1 == session.index;
    _rounds++;
    _roundIndices.add(session.index);
    final available = {
      for (final player in roster)
        if (player.isActive &&
            !player.isMustRest &&
            !player.isEarlyDeparture &&
            (player.lateArrivalRound ?? 1) <= session.index)
          player.id: player,
    };
    final eligible = {
      for (final entry in available.entries)
        if (!session.childcarePlayerIds.contains(entry.key))
          entry.key: entry.value,
    };
    final peerRoster = {
      for (final entry in eligible.entries)
        if (!session.approvedRestIds.contains(entry.key))
          entry.key: entry.value,
    };
    final rosterById = {for (final player in roster) player.id: player};
    final roundNonfixedTeammates = <(String, String)>{};
    final roundOpponents = <(String, String)>{};
    final playingTypes = <String, MatchType>{};
    final mixedTeammates = <(String, String)>{};
    final eligiblePairs = <(String, String), String>{};
    final attendees = available.values.toList();
    for (var i = 0; i < attendees.length; i++) {
      final a = attendees[i];
      for (final b in attendees.skip(i + 1)) {
        if (a.excludedPartnerId == b.id || b.excludedPartnerId == a.id) {
          continue;
        }
        final pair = _pair(a.id, b.id);
        final group = a.gender == b.gender ? a.gender.name : 'cross';
        eligiblePairs[pair] = group;
        _sameCourtPairs[group]!.putIfAbsent(pair, () => 0);
      }
    }
    for (final game in session.games) {
      final court = [
        game.teamA.player1,
        game.teamA.player2,
        game.teamB.player1,
        game.teamB.player2,
      ];
      for (var i = 0; i < court.length; i++) {
        final player = peerRoster[court[i].id];
        if (player == null) continue;
        final teammate = court[i ^ 1];
        if (!_isDesignatedPair(player, rosterById[teammate.id], game.type)) {
          _teammateCoverage.add(player, [teammate], peerRoster.values,
              (peer) => !_isDesignatedPair(player, peer, game.type));
        }
        _opponentCoverage.add(
            player, i < 2 ? court.skip(2) : court.take(2), peerRoster.values);
      }
      for (final player in court) {
        final slots = court.where((p) => p.gender == player.gender).length - 1;
        _sameGenderSlots.update(player.id, (n) => n + slots,
            ifAbsent: () => slots);
      }
      final teams = [
        [game.teamA.player1.id, game.teamA.player2.id],
        [game.teamB.player1.id, game.teamB.player2.id],
      ];
      final quartet = [...teams[0], ...teams[1]]..sort();
      // 各選手の前回出場と比較する。休憩中は履歴を更新しない。
      for (final id in quartet) {
        final peers = quartet.toSet()..remove(id);
        final previous = _previousPeers[id];
        if (previous != null) {
          _overlapCounts[peers.intersection(previous).length]++;
        }
        _previousPeers[id] = peers;
      }
      if (!_quartets.add(quartet.join('\u0000'))) _repeatedQuartets++;
      for (var i = 0; i < quartet.length; i++) {
        for (final b in quartet.skip(i + 1)) {
          final pair = (quartet[i], b);
          final group = eligiblePairs[pair];
          if (group == null) continue;
          _sameCourtPairs[group]!.update(pair, (count) => count + 1);
          _firstSameCourtRound.putIfAbsent(pair, () => _rounds);
        }
      }

      for (final team in teams) {
        final pair = _pair(team.first, team.last);
        _teammates.add(pair);
        if (!_isDesignatedPair(
            rosterById[pair.$1], rosterById[pair.$2], game.type)) {
          roundNonfixedTeammates.add(pair);
        }
        if (game.type == MatchType.mixedDoubles) mixedTeammates.add(pair);
        for (final id in team) {
          playingTypes[id] = game.type;
          if (_lastTypes[id] == game.type) _consecutiveSameType++;
          _lastTypes[id] = game.type;
        }
      }
      for (final a in teams[0]) {
        for (final b in teams[1]) {
          roundOpponents.add(_pair(a, b));
        }
      }
    }

    for (final pair in roundNonfixedTeammates) {
      _nonfixedTeammateCounts.update(pair, (count) => count + 1,
          ifAbsent: () => 1);
    }
    for (final pair in roundOpponents) {
      _opponentCounts.update(pair, (count) => count + 1, ifAbsent: () => 1);
    }
    if (followsPreviousRound) {
      _consecutiveNonfixedTeammateRepeats +=
          roundNonfixedTeammates.intersection(_lastNonfixedTeammates).length;
      _consecutiveOpponentRepeats +=
          roundOpponents.intersection(_lastOpponents).length;
    }
    _lastNonfixedTeammates = roundNonfixedTeammates;
    _lastOpponents = roundOpponents;

    final peers = _sameGenderPeers();
    for (final id in available.keys) {
      final peer = peers[id];
      if (peer == null) continue;
      final prior = _coverageHistory[id] ?? (total: 0.0, rounds: 0);
      _coverageHistory[id] = (
        total: prior.total + peer.met / peer.possible,
        rounds: prior.rounds + 1,
      );
    }

    // Snapshot the denominator before later arrivals can change it.
    if (const {5, 10, 15}.contains(_rounds)) {
      final slotCoverage = <double>[
        for (final MapEntry(key: id, value: peer) in peers.entries)
          if ((_sameGenderSlots[id] ?? 0) > 0)
            peer.met / min(peer.possible, _sameGenderSlots[id]!),
      ]..sort();
      _checkpoints['sameGenderSlotCoverageMeanAt$_rounds'] =
          _mean(slotCoverage);
      _checkpoints['sameGenderSlotCoverageBottomDecileAt$_rounds'] =
          _mean(slotCoverage.take((slotCoverage.length / 10).ceil()));
      for (final gender in Gender.values) {
        final counts = _sameCourtPairs[gender.name]!;
        final prefix = '${gender.name}SameCourt';
        final report = _sameCourtReport(gender.name, counts);
        for (final (checkpoint, metric) in [
          ('Coverage', 'FinalCoverage'),
          ('MinPlayerCoverage', 'MinPlayerCoverage'),
        ]) {
          _checkpoints['$prefix${checkpoint}At$_rounds'] =
              (report['$prefix$metric']! as num).toDouble();
        }
      }
    }
    _addConstrainedAppearances(
        available, session.childcarePlayerIds, playingTypes.keys.toSet());

    // Participants also experience time off court during childcare.
    if (!followsPreviousRound) _waitsIncludingChildcare.clear();
    _waitsIncludingChildcare.removeWhere(
        (id, _) => !available.containsKey(id) || playingTypes.containsKey(id));
    for (final id in available.keys) {
      if (playingTypes.containsKey(id)) continue;
      final streak =
          _waitsIncludingChildcare.update(id, (n) => n + 1, ifAbsent: () => 1);
      if (streak >= 2) _consecutiveWaitsIncludingChildcare++;
      _longestWaitIncludingChildcare =
          max(_longestWaitIncludingChildcare, streak);
    }

    // Each eligible person accrues the same fraction of that round's slots.
    final share =
        eligible.isEmpty ? 0.0 : playingTypes.length / eligible.length;
    // Hold the previous round and current gender allocation fixed.
    if (!followsPreviousRound) _restStreaks.clear();
    _restStreaks.removeWhere((id, _) => !eligible.containsKey(id));
    for (final gender in Gender.values) {
      final ids =
          eligible.values.where((p) => p.gender == gender).map((p) => p.id);
      final waiting = ids.where(_restStreaks.containsKey).length;
      final slots = ids.where(playingTypes.containsKey).length;
      _restFloor += max(0, waiting - slots);
    }
    for (final player in eligible.values) {
      final id = player.id;
      _genders[id] = player.gender;
      _expected.update(id, (old) => old + share, ifAbsent: () => share);
      if (playingTypes.containsKey(id)) {
        _appearances.update(id, (old) => old + 1, ifAbsent: () => 1);
        _restStreaks.remove(id);
      } else {
        final streak =
            _restStreaks.update(id, (old) => old + 1, ifAbsent: () => 1);
        if (streak >= 2) _consecutiveRestEvents++;
        _maxRestStreak = max(_maxRestStreak, streak);
      }
    }

    for (final player in roster) {
      final partnerId = player.mixedPartnerId;
      if (partnerId != null) _fixedMixedIds.add(player.id);
      if (partnerId == null ||
          player.id.compareTo(partnerId) >= 0 ||
          !eligible.containsKey(player.id)) {
        continue;
      }
      final partner = eligible[partnerId];
      if (partner == null ||
          partner.mixedPartnerId != player.id ||
          partner.gender == player.gender ||
          (playingTypes[player.id] != MatchType.mixedDoubles &&
              playingTypes[partnerId] != MatchType.mixedDoubles)) {
        continue;
      }
      _mixedFixedPairOpportunities++;
      if (mixedTeammates.contains(_pair(player.id, partnerId))) {
        _mixedFixedPairSuccesses++;
      }
    }

    for (final gender in Gender.values) {
      final playing = eligible.values
          .where((p) => p.gender == gender && playingTypes.containsKey(p.id))
          .map((p) => p.id)
          .toSet();
      final previous = _lastGenderRosters[gender];
      if (playing.isNotEmpty &&
          previous?.length == playing.length &&
          playing.containsAll(previous!)) {
        _sameGenderRosterRepeats++;
      }
      final earlier = _twoRoundsAgo[gender];
      if (playing.isNotEmpty &&
          earlier != null &&
          earlier.length == playing.length &&
          playing.containsAll(earlier)) {
        _alternatingRepeats.update(gender, (n) => n + 1, ifAbsent: () => 1);
      }
      if (previous != null) _twoRoundsAgo[gender] = previous;
      _lastGenderRosters[gender] = playing;

      // For each MD/WD/XD appearance, expected XD is the share of these
      // slots that was XD for this gender in this round.
      final regular = playing
          .where((id) => playingTypes[id] != MatchType.fixedDoubles)
          .toList();
      if (regular.isEmpty) continue;
      final mixed = regular
          .where((id) => playingTypes[id] == MatchType.mixedDoubles)
          .toSet();
      final mixedShare = mixed.length / regular.length;
      for (final id in regular) {
        _regular.update(id, (n) => n + 1, ifAbsent: () => 1);
        _expectedMixed.update(id, (old) => old + mixedShare,
            ifAbsent: () => mixedShare);
        if (mixed.contains(id)) {
          _actualMixed.update(id, (old) => old + 1, ifAbsent: () => 1);
        }
      }
    }
  }

  void _addConstrainedAppearances(Map<String, Player> available,
      Set<String> childcareIds, Set<String> playingIds) {
    final pairedIds = <String>{};
    final constrainedIds = <String>{};
    for (final player in available.values) {
      final partner = available[player.excludedPartnerId];
      if (partner == null ||
          partner.id == player.id ||
          partner.excludedPartnerId != player.id) {
        continue;
      }
      pairedIds.add(player.id);
      if (!(playingIds.contains(player.id) &&
          playingIds.contains(partner.id))) {
        constrainedIds.add(player.id);
      }
    }

    final eligibleIds = available.keys
        .where((id) => !childcareIds.contains(id) || pairedIds.contains(id))
        .toList();
    if (eligibleIds.isEmpty) return;

    final slots = playingIds.length;
    final capPairs =
        slots > eligibleIds.length / 2 && constrainedIds.isNotEmpty;
    final unrestrictedShare = capPairs
        ? (slots - constrainedIds.length / 2) /
            (eligibleIds.length - constrainedIds.length)
        : slots / eligibleIds.length;

    for (final id in eligibleIds) {
      final share =
          capPairs && constrainedIds.contains(id) ? 0.5 : unrestrictedShare;
      _constrainedExpected.update(id, (old) => old + share,
          ifAbsent: () => share);
      if (playingIds.contains(id)) {
        _constrainedAppearances.update(id, (old) => old + 1, ifAbsent: () => 1);
      }
    }
  }

  Map<String, Object> report() {
    final men = _genders.entries
        .where((entry) => entry.value == Gender.male)
        .map((entry) => (_appearances[entry.key] ?? 0).toDouble())
        .toList();
    final women = _genders.entries
        .where((entry) => entry.value == Gender.female)
        .map((entry) => (_appearances[entry.key] ?? 0).toDouble())
        .toList();

    Iterable<double> mixedDeviation(Iterable<String> ids) => ids.map(
          (id) => ((_actualMixed[id] ?? 0) - _expectedMixed[id]!).abs(),
        );

    // Also detect skew across rounds that offer only one type at a time.
    final deviations = <double>[];
    for (final gender in Gender.values) {
      final ids = _regular.keys.where((id) => _genders[id] == gender);
      if (ids.isEmpty) continue;
      final mixed = ids.fold<int>(0, (n, id) => n + (_actualMixed[id] ?? 0));
      final total = ids.fold<int>(0, (n, id) => n + _regular[id]!);
      deviations.addAll(ids.map((id) =>
          ((_actualMixed[id] ?? 0) - _regular[id]! * mixed / total).abs()));
    }
    final comparisons = _overlapCounts.reduce((a, b) => a + b);
    final squaredSum = _overlapCounts.indexed
        .fold<int>(0, (sum, entry) => sum + entry.$1 * entry.$1 * entry.$2);
    final personal = _coverageHistory.values
        .map((history) => history.total / history.rounds)
        .toList()
      ..sort();
    final teammateCoverage = _teammateCoverage.ratios();
    final opponentCoverage = _opponentCoverage.ratios();
    return {
      'previousCourtComparisons': comparisons,
      'previousCourtOverlapMeanSquare':
          comparisons == 0 ? 0.0 : squaredSum / comparisons,
      for (final (overlap, count) in _overlapCounts.indexed)
        'previousCourtOverlapShare$overlap':
            comparisons == 0 ? 0.0 : count / comparisons,
      'teammateSlotCoverageMean': _mean(teammateCoverage),
      'teammateSlotCoverageBottomDecile':
          _mean(teammateCoverage.take((teammateCoverage.length / 10).ceil())),
      'opponentSlotCoverageMean': _mean(opponentCoverage),
      'opponentSlotCoverageBottomDecile':
          _mean(opponentCoverage.take((opponentCoverage.length / 10).ceil())),
      'sessionMixedMeanAbsoluteDeviation': _mean(deviations),
      'rounds': _rounds,
      ..._checkpoints,
      'consecutiveRestEvents': _consecutiveRestEvents,
      'consecutiveWaitsIncludingChildcare': _consecutiveWaitsIncludingChildcare,
      'longestWaitIncludingChildcare': _longestWaitIncludingChildcare,
      'consecutiveRestFloor': _restFloor,
      'consecutiveRestAboveFloor': _consecutiveRestEvents - _restFloor,
      'sameGenderPersonalAucPlayers': personal.length,
      'sameGenderPersonalAucBottomDecile':
          _mean(personal.take((personal.length / 10).ceil())),
      'maxRestStreak': _maxRestStreak,
      'constrainedAppearanceDeviation': _mean(_constrainedExpected.entries
          .map((e) => ((_constrainedAppearances[e.key] ?? 0) - e.value).abs())),
      'appearanceMeanAbsoluteDeviation': _mean(_expected.entries
          .map((e) => ((_appearances[e.key] ?? 0) - e.value).abs())),
      if (men.isNotEmpty && women.isNotEmpty)
        'genderAppearanceGap': (_mean(men) - _mean(women)).abs(),
      'uniqueTeammatePairs': _teammates.length,
      'uniqueOpponentPairs': _opponentCounts.length,
      'peakNonfixedTeammateCount':
          _nonfixedTeammateCounts.values.fold<int>(0, max),
      'peakOpponentCount': _opponentCounts.values.fold<int>(0, max),
      'consecutiveNonfixedTeammateRepeats': _consecutiveNonfixedTeammateRepeats,
      'consecutiveOpponentRepeats': _consecutiveOpponentRepeats,
      'repeatedQuartets': _repeatedQuartets,
      'mixedFixedPairSuccesses': _mixedFixedPairSuccesses,
      'mixedFixedPairOpportunities': _mixedFixedPairOpportunities,
      'mixedMeanAbsoluteDeviation': _mean(mixedDeviation(_expectedMixed.keys)),
      'nonfixedMixedMeanAbsoluteDeviation': _mean(mixedDeviation(
          _expectedMixed.keys.where((id) => !_fixedMixedIds.contains(id)))),
      'consecutiveSameType': _consecutiveSameType,
      for (final gender in Gender.values)
        '${gender.name}TwoRoundRepeats': _alternatingRepeats[gender] ?? 0,
      'sameGenderRosterRepeats': _sameGenderRosterRepeats,
      for (final entry in _sameCourtPairs.entries)
        ..._sameCourtReport(entry.key, entry.value),
      ..._sameCourtReport(
          'all', {for (final counts in _sameCourtPairs.values) ...counts}),
    };
  }

  Map<String, ({int possible, int met})> _sameGenderPeers() {
    final peers = <String, ({int possible, int met})>{};
    for (final gender in Gender.values) {
      for (final entry in _sameCourtPairs[gender.name]!.entries) {
        for (final id in [entry.key.$1, entry.key.$2]) {
          final old = peers[id] ?? (possible: 0, met: 0);
          peers[id] = (
            possible: old.possible + 1,
            met: old.met + (entry.value > 0 ? 1 : 0),
          );
        }
      }
    }
    return peers;
  }

  Map<String, Object> _sameCourtReport(
      String group, Map<(String, String), int> counts) {
    final average = _mean(counts.values.map((n) => n.toDouble()));
    final variance =
        _mean(counts.values.map((n) => (n - average) * (n - average)));
    final firstRounds = counts.keys.map((pair) => _firstSameCourtRound[pair]);
    final covered = firstRounds.whereType<int>().toList();
    final complete = counts.isNotEmpty && covered.length == counts.length;
    final eligibleByPlayer = <String, int>{};
    final coveredByPlayer = <String, int>{};
    for (final entry in counts.entries) {
      for (final id in [entry.key.$1, entry.key.$2]) {
        eligibleByPlayer.update(id, (n) => n + 1, ifAbsent: () => 1);
        if (entry.value > 0) {
          coveredByPlayer.update(id, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    final playerCoverage = eligibleByPlayer.entries
        .map((entry) => (coveredByPlayer[entry.key] ?? 0) / entry.value)
        .toList();
    final prefix = '${group}SameCourt';
    // Each pair contributes to cumulative coverage from its first meeting
    // through the final round, using the full session's attendance denominator.
    final area = covered.fold(0, (sum, first) => sum + _rounds - first + 1);
    return {
      '${prefix}Mean': average,
      '${prefix}StdDev': sqrt(variance),
      '${prefix}EligiblePairs': counts.length,
      '${prefix}CoverageAuc':
          counts.isEmpty ? 0 : area / (_rounds * counts.length),
      '${prefix}FinalCoverage':
          counts.isEmpty ? 0 : covered.length / counts.length,
      '${prefix}MinPlayerCoverage':
          playerCoverage.isEmpty ? 0 : playerCoverage.reduce(min),
      '${prefix}CompletePlayerShare': playerCoverage.isEmpty
          ? 0
          : playerCoverage.where((coverage) => coverage == 1).length /
              playerCoverage.length,
      '${prefix}Complete': complete ? 1 : 0,
      '${prefix}FirstCompleteRound':
          complete ? _roundIndices[covered.reduce(max) - 1] : 0,
      '${prefix}CountSpread': counts.isEmpty
          ? 0
          : counts.values.reduce(max) - counts.values.reduce(min),
    };
  }

  static bool _isDesignatedPair(Player? a, Player? b, MatchType type) {
    if (a == null || b == null) return false;
    return switch (type) {
      MatchType.maleDoubles ||
      MatchType.femaleDoubles =>
        a.gender == b.gender &&
            a.sameGenderPartnerId == b.id &&
            b.sameGenderPartnerId == a.id,
      MatchType.mixedDoubles => a.gender != b.gender &&
          a.mixedPartnerId == b.id &&
          b.mixedPartnerId == a.id,
      MatchType.fixedDoubles => false,
    };
  }

  static (String, String) _pair(String a, String b) =>
      a.compareTo(b) < 0 ? (a, b) : (b, a);

  static double _mean(Iterable<double> values) {
    var sum = 0.0;
    var count = 0;
    for (final value in values) {
      sum += value;
      count++;
    }
    return count == 0 ? 0 : sum / count;
  }
}

/// Counts distinct peers relative to the slots and eligible peers of each gender.
class _PeerSlotCoverage {
  final _slots = <(String, Gender), int>{};
  final _eligible = <(String, Gender), Set<String>>{};
  final _encountered = <(String, Gender), Set<String>>{};

  void add(Player player, Iterable<Player> peers, Iterable<Player> roster,
      [bool Function(Player)? accepts]) {
    final peersByGender = <Gender, Set<String>>{};
    for (final peer in peers) {
      (peersByGender[peer.gender] ??= {}).add(peer.id);
    }

    for (final peer in roster) {
      if (!peersByGender.containsKey(peer.gender) ||
          peer.id == player.id ||
          peer.excludedPartnerId == player.id ||
          player.excludedPartnerId == peer.id ||
          (accepts != null && !accepts(peer))) {
        continue;
      }
      final key = (player.id, peer.gender);
      (_eligible[key] ??= {}).add(peer.id);
      if (peersByGender[peer.gender]!.contains(peer.id)) {
        (_encountered[key] ??= {}).add(peer.id);
      }
    }
    for (final entry in peersByGender.entries) {
      final count = entry.value.length;
      _slots.update((player.id, entry.key), (n) => n + count,
          ifAbsent: () => count);
    }
  }

  List<double> ratios() {
    final opportunities = <String, int>{};
    final encounters = <String, int>{};
    for (final entry in _eligible.entries) {
      final key = entry.key;
      final slots = min(entry.value.length, _slots[key]!);
      final covered = _encountered[key]?.length ?? 0;
      opportunities.update(key.$1, (n) => n + slots, ifAbsent: () => slots);
      encounters.update(key.$1, (n) => n + covered, ifAbsent: () => covered);
    }
    return [
      for (final entry in opportunities.entries)
        encounters[entry.key]! / entry.value,
    ]..sort();
  }
}
