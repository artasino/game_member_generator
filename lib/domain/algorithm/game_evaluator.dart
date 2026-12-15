import 'dart:math';

import 'package:game_member_generator/domain/algorithm/penalty_weights.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';

import '../entities/game.dart';
import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import '../entities/team.dart';
import 'automatic_match_constraints.dart';
import 'group_history.dart';

typedef _CourtSlot = ({List<PlayerWithStats> roster, int index});

/// evaluate which game member is better by given players
class GameEvaluator {
  /// 全体のセッションスコアを計算する
  SessionScore evaluateSession({
    required List<MatchType> matchTypes,
    required List<PlayerWithStats> selectedMales,
    required List<PlayerWithStats> benchMales,
    required List<PlayerWithStats> selectedFemales,
    required List<PlayerWithStats> benchFemales,
    int? strongRestThreshold,
    List<Set<String>> previousMaleSelections = const [],
    List<Set<String>> previousFemaleSelections = const [],
  }) {
    final selected = [...selectedMales, ...selectedFemales];
    if (AutomaticMatchConstraints.rosterError(
              selected.map((p) => p.player),
              matchTypes.length,
            ) !=
            null ||
        selectedMales.length < matchTypes.requiredPlayerCount(isMale: true) ||
        selectedFemales.length <
            matchTypes.requiredPlayerCount(isMale: false)) {
      return SessionScore(double.infinity, const []);
    }

    double score = 0;
    final restThreshold = strongRestThreshold ??
        GameEvaluator.strongRestThreshold(
          selectedMales.length +
              selectedFemales.length +
              benchMales.length +
              benchFemales.length,
          matchTypes.length * 4,
        );

    // 1. 同一メンバー選出ペナルティ
    score += _calculateIdenticalSelectionPenalty(
        selectedMales, previousMaleSelections);
    score += _calculateIdenticalSelectionPenalty(
        selectedFemales, previousFemaleSelections);

    // 2. 休み関連のペナルティ/ゲイン
    score += calculateRestTogetherPenalty(benchMales);
    score += calculateRestTogetherPenalty(benchFemales);
    score += calculateConsecutiveRestPenalty(
      benchMales,
      strongRestThreshold: restThreshold,
    );
    score += calculateConsecutiveRestPenalty(
      benchFemales,
      strongRestThreshold: restThreshold,
    );
    score += calculateSessionsFromLastRestPenalty(
        [...selectedMales, ...selectedFemales]);

    // 3. 試合構成の最適化とペナルティ
    final bestGames = <Game>[];
    int maleOffset = 0;
    int femaleOffset = 0;

    // FD枠のプレイヤーをまとめて取得し、固定シードでシャッフルして男女をランダムに混ぜる
    final flexPlayers = [
      ...selectedMales.skip(matchTypes
          .where((t) => t != MatchType.fixedDoubles)
          .fold(0, (sum, t) => sum + t.requiredMaleCount)),
      ...selectedFemales.skip(matchTypes
          .where((t) => t != MatchType.fixedDoubles)
          .fold(0, (sum, t) => sum + t.requiredFemaleCount)),
    ];
    flexPlayers.shuffle(Random(42));
    int flexOffset = 0;

    final courtsByType = <MatchType, List<List<PlayerWithStats>>>{};
    for (final type in matchTypes) {
      final List<PlayerWithStats> roster;
      if (type == MatchType.fixedDoubles) {
        roster = flexPlayers.skip(flexOffset).take(4).toList();
        flexOffset += 4;
      } else {
        roster = [
          ...selectedMales.skip(maleOffset).take(type.requiredMaleCount),
          ...selectedFemales.skip(femaleOffset).take(type.requiredFemaleCount),
        ];
        maleOffset += type.requiredMaleCount;
        femaleOffset += type.requiredFemaleCount;
      }
      (courtsByType[type] ??= []).add(roster);
    }
    _bringSelectedPartnersIntoMixed(courtsByType);
    for (final gameScore in _assignTeams(matchTypes, courtsByType)) {
      if (gameScore.game.type == MatchType.fixedDoubles) {
        score += PenaltyWeights.typeImbalance * 2;
      }
      score += gameScore.score;
      bestGames.add(gameScore.game);
    }

    return SessionScore(score, bestGames);
  }

  /// Assigns selected fixed pairs to mixed doubles after a roster change.
  List<Game> prioritizeMixedPairs(
    List<Game> games,
    Set<String> preferredMixedIds,
    PlayerStatsPool pool,
  ) {
    if (preferredMixedIds.isEmpty) return games;

    final stats = {for (final player in pool.all) player.id: player};
    final pairedIds = <String>{};
    for (final game in games) {
      if (game.type != MatchType.mixedDoubles) continue;
      for (final team in [game.teamA, game.teamB]) {
        final a = stats[team.player1.id];
        final b = stats[team.player2.id];
        if (a != null && b != null && _isFixedPair(a, b, game.type)) {
          pairedIds.addAll([a.id, b.id]);
        }
      }
    }
    if (pairedIds.containsAll(preferredMixedIds)) return games;

    final courtsByType = <MatchType, List<List<PlayerWithStats>>>{};
    for (final game in games) {
      final roster = [
        stats[game.teamA.player1.id]!,
        stats[game.teamA.player2.id]!,
        stats[game.teamB.player1.id]!,
        stats[game.teamB.player2.id]!,
      ];
      if (game.type == MatchType.mixedDoubles) {
        roster.sort(
            (a, b) => a.player.gender.index.compareTo(b.player.gender.index));
      }
      (courtsByType[game.type] ??= []).add(roster);
    }
    _bringSelectedPartnersIntoMixed(courtsByType, preferredMixedIds);
    return [
      for (final score in _assignTeams(
        games.map((game) => game.type),
        courtsByType,
      ))
        preferRecentPartnerVariety(score.game, stats),
    ];
  }

  Iterable<GameScore> _assignTeams(
    Iterable<MatchType> matchTypes,
    Map<MatchType, List<List<PlayerWithStats>>> courtsByType,
  ) sync* {
    final rosters = {
      for (final entry in courtsByType.entries)
        entry.key: _keepFixedPairsOnSameCourt(entry.key, entry.value).iterator,
    };
    for (final type in matchTypes) {
      final courts = rosters[type]!..moveNext();
      final roster = courts.current;
      yield type == MatchType.mixedDoubles
          ? getBestMixedGame(
              type, roster.take(2).toList(), roster.skip(2).toList())
          : getBestGameForFour(type, roster);
    }
  }

  void _bringSelectedPartnersIntoMixed(
    Map<MatchType, List<List<PlayerWithStats>>> courtsByType, [
    Set<String> preferredMixedIds = const {},
  ]) {
    const mixedType = MatchType.mixedDoubles;
    final mixedCourts = courtsByType[mixedType];
    if (mixedCourts == null || courtsByType.length == 1) return;
    final mixedPlayers = {
      for (final roster in mixedCourts)
        for (final player in roster) player.id: player,
    };
    if (preferredMixedIds.isEmpty &&
        mixedPlayers.values.every((p) => p.player.mixedPartnerId == null)) {
      return;
    }

    final positions = <String, _CourtSlot>{
      for (final courts in courtsByType.values)
        for (final roster in courts)
          for (var index = 0; index < roster.length; index++)
            roster[index].id: (roster: roster, index: index),
    };
    final lockedIds = <String>{};
    final incoming = <_CourtSlot>[];

    void reservePair(PlayerWithStats player) {
      if (lockedIds.length >= mixedCourts.length * 4 ||
          lockedIds.contains(player.id)) {
        return;
      }
      final partnerSlot = positions[player.player.mixedPartnerId];
      if (partnerSlot == null) return;
      final partner = partnerSlot.roster[partnerSlot.index];
      if (!_isFixedPair(player, partner, mixedType)) return;

      lockedIds.addAll([player.id, partner.id]);
      if (!mixedPlayers.containsKey(player.id)) {
        incoming.add(positions[player.id]!);
      }
      if (!mixedPlayers.containsKey(partner.id)) incoming.add(partnerSlot);
    }

    // Explicitly requested pairs take precedence after a rest-to-play swap.
    for (final id in preferredMixedIds) {
      final slot = positions[id];
      if (slot == null) continue;
      final player = slot.roster[slot.index];
      if (preferredMixedIds.contains(player.player.mixedPartnerId)) {
        reservePair(player);
      }
    }
    // Reserve all pairs already in mixed doubles before adding split pairs.
    for (final player in mixedPlayers.values) {
      if (mixedPlayers.containsKey(player.player.mixedPartnerId)) {
        reservePair(player);
      }
    }
    for (final player in mixedPlayers.values) {
      reservePair(player);
    }
    if (incoming.isEmpty) return;

    final replaceable = <Gender, List<_CourtSlot>>{};
    for (final player in mixedPlayers.values) {
      if (!lockedIds.contains(player.id)) {
        (replaceable[player.player.gender] ??= []).add(positions[player.id]!);
      }
    }
    // An admitted pair reserves one slot per gender. Replace only unlocked
    // players of that gender so each court's capacity and composition hold.
    for (final outside in incoming) {
      final partner = outside.roster[outside.index];
      final inside = replaceable[partner.player.gender]!.removeLast();
      outside.roster[outside.index] = inside.roster[inside.index];
      inside.roster[inside.index] = partner;
    }
  }

  bool _isFixedPair(PlayerWithStats a, PlayerWithStats b, MatchType type) =>
      AutomaticMatchConstraints.isFixedPair(a.player, b.player, type);

  List<List<PlayerWithStats>> _keepFixedPairsOnSameCourt(
    MatchType type,
    List<List<PlayerWithStats>> courts,
  ) {
    if (courts.length < 2 || type == MatchType.fixedDoubles) return courts;
    final positions = {
      for (var i = 0; i < courts.length; i++)
        for (final player in courts[i]) player.id: (player, i),
    };
    final pairs = <(PlayerWithStats, PlayerWithStats, int)>[];
    final pairedIds = <String>{};
    var needsRepair = false;
    for (final (player, court) in positions.values) {
      if (pairedIds.contains(player.id)) continue;
      final target = positions[
          AutomaticMatchConstraints.fixedPartnerId(player.player, type)];
      if (target == null || !_isFixedPair(player, target.$1, type)) continue;
      final (partner, partnerCourt) = target;
      needsRepair |= court != partnerCourt;
      pairs.add((player, partner, court));
      pairedIds.addAll([player.id, partner.id]);
    }
    if (!needsRepair) return courts;

    // Keep each forced pair together while preserving the roster for this type.
    final repaired = List.generate(courts.length, (_) => <PlayerWithStats>[]);
    for (final (a, b, preferredCourt) in pairs) {
      final court = repaired[preferredCourt].length < 4
          ? repaired[preferredCourt]
          : repaired.firstWhere((court) => court.length < 4);
      court.addAll([a, b]);
    }
    final free = positions.values
        .map((entry) => entry.$1)
        .where((player) => !pairedIds.contains(player.id));
    if (type == MatchType.mixedDoubles) {
      final males = free
          .where((p) => MatchType.maleDoubles.isAppropriateFor(p.player.gender))
          .iterator;
      final females = free
          .where(
              (p) => MatchType.femaleDoubles.isAppropriateFor(p.player.gender))
          .iterator;
      for (final court in repaired) {
        while (court.length < 4) {
          males.moveNext();
          females.moveNext();
          court.addAll([males.current, females.current]);
        }
        // The evaluator expects the two men before the two women.
        court.sort(
            (a, b) => a.player.gender.index.compareTo(b.player.gender.index));
      }
    } else {
      final remaining = free.iterator;
      for (final court in repaired) {
        while (court.length < 4) {
          remaining.moveNext();
          court.add(remaining.current);
        }
      }
    }
    return repaired;
  }

  bool _respectsFixedPairs(
    MatchType type,
    PlayerWithStats a,
    PlayerWithStats b,
    PlayerWithStats c,
    PlayerWithStats d,
  ) =>
      !_isFixedPair(a, c, type) &&
      !_isFixedPair(a, d, type) &&
      !_isFixedPair(b, c, type) &&
      !_isFixedPair(b, d, type);

  double _calculateIdenticalSelectionPenalty(
    List<PlayerWithStats> selected,
    List<Set<String>> previousSelections,
  ) {
    if (previousSelections.isEmpty) return 0;
    final currentIds = selected.map((p) => p.player.id).toSet();
    for (final prev in previousSelections) {
      if (prev.length == currentIds.length && prev.every(currentIds.contains)) {
        return PenaltyWeights.identicalSelectionPenalty;
      }
    }
    return 0;
  }

  /// 試合内のチーム分けペナルティ計算
  double _calculateGamePenalty(MatchType type, PlayerWithStats p1,
      PlayerWithStats p2, PlayerWithStats p3, PlayerWithStats p4) {
    double penalty = 0;

    for (var ps in [p1, p2, p3, p4]) {
      penalty += _calculateTypeImbalancePenalty(ps, type) *
          PenaltyWeights.typeImbalance;
      penalty += _calculateSameTypeAsPrevious(ps, type);
    }

    // FD (Fixed Doubles) の場合はペアや対戦相手の重複を評価しない（試合数・種目のみを考慮）
    if (type == MatchType.fixedDoubles) {
      return penalty;
    }

    penalty += _calculatePairCountPenalty(type, p1, p2, p3, p4);
    penalty += _calculateOpponentCountPenalty(p1, p2, p3, p4);
    return penalty;
  }

  /// After court selection, refine pairs within the existing court.
  Game preferRecentPartnerVariety(
    Game game,
    Map<String, PlayerWithStats> selected,
  ) {
    if (game.type == MatchType.fixedDoubles) return game;
    final a = selected[game.teamA.player1.id]!;
    final b = selected[game.teamA.player2.id]!;
    final c = selected[game.teamB.player1.id]!;
    final d = selected[game.teamB.player2.id]!;
    final currentRecent = _recentPairWeight(a, b) + _recentPairWeight(c, d);
    if (currentRecent == 0) return game;

    final currentCost = _calculatePairCountPenalty(game.type, a, b, c, d) +
        _calculateOpponentCountPenalty(a, b, c, d);
    var bestWeightedCost =
        currentCost + currentRecent * PenaltyWeights.pairRepeat;
    var best = game;
    for (final (p, q, r) in [(c, b, d), (d, b, c)]) {
      if (game.type == MatchType.mixedDoubles &&
          (a.player.gender == p.player.gender ||
              q.player.gender == r.player.gender)) {
        continue;
      }

      if (!_respectsFixedPairs(game.type, a, p, q, r)) continue;
      final recent = _recentPairWeight(a, p) + _recentPairWeight(q, r);
      if (recent >= currentRecent) continue;

      final cost = _calculatePairCountPenalty(game.type, a, p, q, r) +
          _calculateOpponentCountPenalty(a, p, q, r);
      // Allow at most one extra historical pair repetition's worth of cost.
      if (cost > currentCost + PenaltyWeights.pairRepeat) continue;
      final weightedCost = cost + recent * PenaltyWeights.pairRepeat;
      if (weightedCost < bestWeightedCost) {
        bestWeightedCost = weightedCost;
        best =
            Game(game.type, Team(a.player, p.player), Team(q.player, r.player));
      }
    }
    return best;
  }

  int _recentPairWeight(PlayerWithStats player, PlayerWithStats partner) =>
      player.stats.recentPartnerWeights[partner.player.id] ?? 0;

  /// 4人の中で最適なチーム分け（3パターン）を決定
  GameScore getBestGameForFour(MatchType type, List<PlayerWithStats> p) {
    if (p.length < 4) {
      throw StateError('1コートに必要な4人の出場者がそろっていません。');
    }
    final patterns = [
      [p[0], p[1], p[2], p[3]],
      [p[0], p[2], p[1], p[3]],
      [p[0], p[3], p[1], p[2]],
    ];
    return _findBestPattern(type, patterns);
  }

  /// 混合ダブルスで最適なチーム分け（2パターン）を決定
  GameScore getBestMixedGame(
      MatchType type, List<PlayerWithStats> ms, List<PlayerWithStats> fs) {
    if (ms.length < 2 || fs.length < 2) {
      throw StateError('混合ダブルスに必要な男女各2人がそろっていません。');
    }
    final patterns = [
      [ms[0], fs[0], ms[1], fs[1]],
      [ms[0], fs[1], ms[1], fs[0]],
    ];
    return _findBestPattern(type, patterns);
  }

  GameScore _findBestPattern(
      MatchType type, List<List<PlayerWithStats>> patterns) {
    double minScore = double.infinity;
    late Game bestGame;

    for (final pattern in patterns) {
      if (!_respectsFixedPairs(
        type,
        pattern[0],
        pattern[1],
        pattern[2],
        pattern[3],
      )) {
        continue;
      }
      double score = _calculateGamePenalty(
          type, pattern[0], pattern[1], pattern[2], pattern[3]);
      if (score < minScore) {
        minScore = score;
        bestGame = Game(type, Team(pattern[0].player, pattern[1].player),
            Team(pattern[2].player, pattern[3].player));
      }
    }
    // 同じ4人ならチーム分けによらず一定なので、1面につき一度だけ評価する。
    minScore += _courtDiversityPenalty(patterns.first);
    return GameScore(minScore, bestGame);
  }

  /// Evaluates the diversity cost of the actual teams on a court.
  double calculateGameDiversityPenalty(
    Game game,
    Map<String, PlayerWithStats> stats,
  ) {
    final a = stats[game.teamA.player1.id]!;
    final b = stats[game.teamA.player2.id]!;
    final c = stats[game.teamB.player1.id]!;
    final d = stats[game.teamB.player2.id]!;
    final quartet = _courtDiversityPenalty([a, b, c, d]);
    if (game.type == MatchType.fixedDoubles) return quartet;
    final recentPartners =
        (_isFixedPair(a, b, game.type) ? 0 : _recentPairWeight(a, b)) +
            (_isFixedPair(c, d, game.type) ? 0 : _recentPairWeight(c, d));
    return quartet +
        _calculatePairCountPenalty(game.type, a, b, c, d) +
        _calculateOpponentCountPenalty(a, b, c, d) +
        recentPartners * PenaltyWeights.pairRepeat;
  }

  double calculateGameTypePenalty(
    Game game,
    Map<String, PlayerWithStats> stats,
  ) {
    final players = [
      stats[game.teamA.player1.id]!,
      stats[game.teamA.player2.id]!,
      stats[game.teamB.player1.id]!,
      stats[game.teamB.player2.id]!,
    ];
    return players.fold(
        0.0,
        (sum, player) =>
            sum +
            _calculateTypeImbalancePenalty(player, game.type) *
                PenaltyWeights.typeImbalance +
            _calculateSameTypeAsPrevious(player, game.type));
  }

  /// Repeatedly playing on different courts raises priority gradually.
  /// A past meeting reduces the bonus, which is bounded for each pair.
  static double courtOpportunityBonus(List<PlayerWithStats> players,
      {Set<Gender>? genders}) {
    var bonus = 0.0;
    for (var i = 0; i < players.length; i++) {
      final a = players[i];
      if (genders != null && !genders.contains(a.player.gender)) continue;
      for (var j = i + 1; j < players.length; j++) {
        final b = players[j];
        if (a.player.gender != b.player.gender) continue;
        final count = a.stats.courtCount(b.id);
        final missed = (a.stats.coAppearanceCounts[b.id] ?? 0) - count;
        if (missed <= 0) continue;
        bonus +=
            PenaltyWeights.sameCourt * 2 * missed / (missed + 4) / (count + 1);
      }
    }
    return bonus;
  }

  /// Components used during court search, before the final team refinement.
  Map<String, double> courtSearchCosts(
      Game game, Map<String, PlayerWithStats> stats) {
    final a = stats[game.teamA.player1.id]!;
    final b = stats[game.teamA.player2.id]!;
    final c = stats[game.teamB.player1.id]!;
    final d = stats[game.teamB.player2.id]!;
    final players = [a, b, c, d];
    final repeatedCourt = _sameCourtPenalty(players);
    return {
      'sameCourt': repeatedCourt,
      'quartet': _quartetPenalty(players),
      'matchType': calculateGameTypePenalty(game, stats),
      if (game.type != MatchType.fixedDoubles) ...{
        'partners': _calculatePairCountPenalty(game.type, a, b, c, d),
        'opponents': _calculateOpponentCountPenalty(a, b, c, d),
      },
    };
  }

  double _courtDiversityPenalty(List<PlayerWithStats> players) =>
      _sameCourtPenalty(players) + _quartetPenalty(players);

  double _sameCourtPenalty(List<PlayerWithStats> players) {
    var cost = 0.0;
    for (var i = 0; i < players.length; i++) {
      final a = players[i];
      for (var j = i + 1; j < players.length; j++) {
        final b = players[j];
        final count = a.stats.courtCount(b.id);
        if (count == 0) continue;
        final weight = a.player.gender == b.player.gender
            ? PenaltyWeights.sameCourt * 2
            : PenaltyWeights.sameCourt;
        cost += weight * count / (count + 1);
      }
    }
    return cost;
  }

  double _quartetPenalty(List<PlayerWithStats> players) {
    final weights = players.first.stats.quartetWeights;
    if (weights.isEmpty) return 0;
    final key = GroupHistory.key(players.map((player) => player.id));
    return (weights[key] ?? 0) * PenaltyWeights.quartetRepeat;
  }

  // score is minus (gain for resting last time)
  double calculateSessionsFromLastRestPenalty(
      List<PlayerWithStats> availablePlayers) {
    var score = 0.0;
    for (var ps in availablePlayers) {
      if (ps.stats.restedLastTime) {
        score -= PenaltyWeights.lastTimeRestedGain;
      }
    }
    return score;
  }

  static int strongRestThreshold(int availablePlayers, int slots) {
    if (slots <= 0) return 2;
    return max(2, (availablePlayers + slots - 1) ~/ slots);
  }

  double calculateConsecutiveRestPenalty(
    List<PlayerWithStats> restingPlayers, {
    required int strongRestThreshold,
  }) {
    double penalty = 0;
    for (final player in restingPlayers) {
      final streak = player.stats.consecutiveRests + 1;
      if (streak < 2) continue;
      if (streak < strongRestThreshold) {
        penalty += PenaltyWeights.shortConsecutiveRestPenalty *
            (streak - 1) /
            (strongRestThreshold - 2);
        continue;
      }
      final excess = streak - strongRestThreshold;
      penalty += PenaltyWeights.consecutiveRestPenalty;
      if (excess > 0) {
        penalty +=
            (excess + 1) * (excess + 1) * PenaltyWeights.consecutiveRestPenalty;
      }
    }
    return penalty;
  }

  /// 一緒に休みになった回数に基づくペナルティ（同性内のみ）
  double calculateRestTogetherPenalty(List<PlayerWithStats> restingPlayers) {
    double penalty = 0.0;
    int maxCount = 0;
    for (int i = 0; i < restingPlayers.length; i++) {
      for (int j = i + 1; j < restingPlayers.length; j++) {
        final p1 = restingPlayers[i];
        final p2 = restingPlayers[j];
        if (p1.player.gender == p2.player.gender) {
          final count = p1.stats.restTogetherCounts[p2.player.id] ?? 0;
          final recent = p1.stats.recentRestTogetherWeights[p2.id] ?? 0;
          penalty += GroupHistory.withModestRecency(count, recent) *
              PenaltyWeights.restTogether;
          maxCount = max(maxCount, count);
        }
      }
    }
    penalty += maxCount * PenaltyWeights.restTogetherMaxBonus;
    return penalty;
  }

  double _calculateTypeImbalancePenalty(PlayerWithStats ps, MatchType type) {
    final counts = ps.stats.typeCounts;
    final targetTypeCount = counts[type] ?? 0;
    final totalMatches = counts.values.fold(0, (sum, count) => sum + count) + 1;

    if (!type.isAppropriateFor(ps.player.gender)) return 0;
    final ratio = (targetTypeCount + 1) / totalMatches;
    final balance = ps.stats.mixedBalance;
    if (balance == null || type == MatchType.fixedDoubles) return ratio;
    // 同性枠に占める混合の割合を基準に、不足している種目を優遇する。
    // 過去の偏りで他の評価を圧倒しないよう差は1回分で頭打ちにする。
    final excess = balance.capped;
    return ratio +
        (type == MatchType.mixedDoubles ? excess : -excess) *
            PenaltyWeights.mixedOpportunityFactor;
  }

  double _calculateSameTypeAsPrevious(
      PlayerWithStats player, MatchType matchType) {
    if (player.stats.lastMatchType == matchType) {
      return PenaltyWeights.sameTypeAsPrevious;
    }
    return 0.0;
  }

  double _calculatePairCountPenalty(
    MatchType type,
    PlayerWithStats p1,
    PlayerWithStats p2,
    PlayerWithStats p3,
    PlayerWithStats p4,
  ) {
    double count(PlayerWithStats a, PlayerWithStats b) {
      if (_isFixedPair(a, b, type)) return 0;
      return (a.stats.partnerCounts[b.id] ?? 0).toDouble();
    }

    return (count(p1, p2) + count(p3, p4)) * PenaltyWeights.pairRepeat;
  }

  double _calculateOpponentCountPenalty(PlayerWithStats p1, PlayerWithStats p2,
      PlayerWithStats p3, PlayerWithStats p4) {
    var penalty = 0.0;
    final opponentsA = [p3, p4];

    for (var p in [p1, p2]) {
      for (var opp in opponentsA) {
        penalty += GroupHistory.withModestRecency(
              p.stats.opponentCounts[opp.id] ?? 0,
              p.stats.recentOpponentWeights[opp.id] ?? 0,
            ) *
            PenaltyWeights.opponentRepeat;
      }
    }
    return penalty;
  }
}
