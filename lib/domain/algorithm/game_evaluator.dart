import 'package:game_member_generator/domain/algorithm/penalty_weights.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';

import '../entities/game.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/player_with_stats.dart';
import '../entities/team.dart';
import '../services/court_balance.dart';
import 'attendance_scoring.dart';
import 'search_evaluation_cache.dart';
import 'court_arrangement.dart';
import 'group_history.dart';

/// セッションの出場評価と、配置後のコート評価を元の順で合算する。
class GameEvaluator with AttendanceScoring {
  GameEvaluator() : _cache = null;
  GameEvaluator._search(this._cache);
  final SearchEvaluationCache? _cache;

  GameEvaluator forSearch([SearchEvaluationCache? cache]) =>
      runtimeType == GameEvaluator
          ? GameEvaluator._search(cache ?? SearchEvaluationCache())
          : this;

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
    final requiredMen = matchTypes.requiredPlayerCount(isMale: true);
    final requiredWomen = matchTypes.requiredPlayerCount(isMale: false);
    AttendanceScore evaluateAttendance() => scoreAttendance(
          selectedMales: selectedMales,
          selectedFemales: selectedFemales,
          benchMales: benchMales,
          benchFemales: benchFemales,
          requiredMen: requiredMen,
          requiredWomen: requiredWomen,
          courtCount: matchTypes.length,
          strongRestThreshold: strongRestThreshold,
          previousMaleSelections: previousMaleSelections,
          previousFemaleSelections: previousFemaleSelections,
        );
    final attendance =
        _cache?.attendance(benchMales, benchFemales, evaluateAttendance) ??
            evaluateAttendance();
    var score = attendance.score;
    if (!score.isFinite) return SessionScore(score, const []);
    final bestGames = <Game>[];
    final rosters = CourtArrangement.distribute(
        matchTypes, selectedMales, selectedFemales, requiredMen, requiredWomen);
    if (attendance.hasPartners) {
      CourtArrangement.arrangeFixedPairs(matchTypes, rosters);
    }
    for (var i = 0; i < matchTypes.length; i++) {
      final gameScore = _cachedCourtScore(i, matchTypes[i], rosters[i]);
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
        if (a != null &&
            b != null &&
            CourtArrangement.isFixedPair(a, b, game.type)) {
          pairedIds.addAll([a.id, b.id]);
        }
      }
    }
    if (pairedIds.containsAll(preferredMixedIds)) return games;

    final types = games.map((game) => game.type).toList();
    final rosters = <List<PlayerWithStats>>[];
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
      rosters.add(roster);
    }
    CourtArrangement.arrangeFixedPairs(types, rosters, preferredMixedIds);
    return [
      for (var i = 0; i < types.length; i++)
        preferRecentPartnerVariety(
            _cachedCourtScore(i, types[i], rosters[i]).game, stats),
    ];
  }

  GameScore _cachedCourtScore(
          int index, MatchType type, List<PlayerWithStats> roster) =>
      _cache?.court(index, type, roster, _scoreCourt) ??
      _scoreCourt(type, roster);

  GameScore _scoreCourt(MatchType type, List<PlayerWithStats> roster) => type ==
          MatchType.mixedDoubles
      ? getBestMixedGame(type, roster.take(2).toList(), roster.skip(2).toList())
      : getBestGameForFour(type, roster);

  bool _respectsFixedPairs(
    MatchType type,
    PlayerWithStats a,
    PlayerWithStats b,
    PlayerWithStats c,
    PlayerWithStats d,
  ) =>
      !CourtArrangement.isFixedPair(a, c, type) &&
      !CourtArrangement.isFixedPair(a, d, type) &&
      !CourtArrangement.isFixedPair(b, c, type) &&
      !CourtArrangement.isFixedPair(b, d, type);

  double _typeCost(MatchType type, List<PlayerWithStats> players) {
    var score = 0.0;
    for (final player in players) {
      score += _calculateTypeImbalancePenalty(player, type) *
          PenaltyWeights.typeImbalance;
      score += _calculateSameTypeAsPrevious(player, type);
    }
    return score;
  }

  // 探索、確定前のペア調整、別案比較で同じ内訳を使う。
  ({double partners, double opponents}) _teamCosts(
      MatchType type,
      PlayerWithStats a,
      PlayerWithStats b,
      PlayerWithStats c,
      PlayerWithStats d) {
    if (type == MatchType.fixedDoubles) return (partners: 0.0, opponents: 0.0);
    return (
      partners: _calculatePairCountPenalty(type, a, b, c, d),
      opponents: _calculateOpponentCountPenalty(a, b, c, d),
    );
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

    final current = _teamCosts(game.type, a, b, c, d);
    final currentCost = current.partners + current.opponents;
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

      final candidate = _teamCosts(game.type, a, p, q, r);
      final cost = candidate.partners + candidate.opponents;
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
      final costs =
          _teamCosts(type, pattern[0], pattern[1], pattern[2], pattern[3]);
      final score = _typeCost(type, pattern) + costs.partners + costs.opponents;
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
    final recentPartners = (CourtArrangement.isFixedPair(a, b, game.type)
            ? 0
            : _recentPairWeight(a, b)) +
        (CourtArrangement.isFixedPair(c, d, game.type)
            ? 0
            : _recentPairWeight(c, d));
    final costs = _teamCosts(game.type, a, b, c, d);
    return quartet +
        costs.partners +
        costs.opponents +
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
    return _typeCost(game.type, players);
  }

  /// Components used during court search, before the final team refinement.
  Map<String, double> courtSearchCosts(
      Game game, Map<String, PlayerWithStats> stats) {
    final a = stats[game.teamA.player1.id]!;
    final b = stats[game.teamA.player2.id]!;
    final c = stats[game.teamB.player1.id]!;
    final d = stats[game.teamB.player2.id]!;
    final players = [a, b, c, d];
    final costs = _teamCosts(game.type, a, b, c, d);
    return {
      'sameCourt': _sameCourtPenalty(players),
      'quartet': _quartetPenalty(players),
      'matchType': calculateGameTypePenalty(game, stats),
      if (game.type != MatchType.fixedDoubles) ...{
        'partners': costs.partners,
        'opponents': costs.opponents,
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
        cost += PenaltyWeights.sameCourt * CourtBalance.costOfPair(a, b);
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

  static int strongRestThreshold(int availablePlayers, int slots) =>
      AttendanceScoring.threshold(availablePlayers, slots);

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
      if (CourtArrangement.isFixedPair(a, b, type)) return 0;
      final n = a.stats.partnerCounts[b.id] ?? 0;
      // 最初の重複を1回分とし、以後は同席と同じ曲線で評価する。
      return (1 - CourtBalance.novelty(n)) / (1 - CourtBalance.novelty(1));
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
