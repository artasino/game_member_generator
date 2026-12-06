import 'dart:math';

import 'package:game_member_generator/domain/algorithm/penalty_weights.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';

import '../entities/game.dart';
import '../entities/match_type.dart';
import '../entities/player_with_stats.dart';
import '../entities/team.dart';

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

    for (var type in matchTypes) {
      final GameScore gameScore;
      if (type == MatchType.maleDoubles) {
        final players = selectedMales.skip(maleOffset).take(4).toList();
        gameScore = getBestGameForFour(type, players);
        maleOffset += 4;
      } else if (type == MatchType.femaleDoubles) {
        final players = selectedFemales.skip(femaleOffset).take(4).toList();
        gameScore = getBestGameForFour(type, players);
        femaleOffset += 4;
      } else if (type == MatchType.mixedDoubles) {
        final ms = selectedMales.skip(maleOffset).take(2).toList();
        final fs = selectedFemales.skip(femaleOffset).take(2).toList();
        gameScore = getBestMixedGame(type, ms, fs);
        maleOffset += 2;
        femaleOffset += 2;
      } else if (type == MatchType.fixedDoubles) {
        // FD: シャッフル済みの柔軟枠から4人取る
        final players = flexPlayers.skip(flexOffset).take(4).toList();
        gameScore = getBestGameForFour(type, players);
        flexOffset += 4;
        // FD自体にペナルティを課して、他の形式（MD/WD/XD）が組めるならそちらを優先するようにする
        score += PenaltyWeights.typeImbalance * 2;
      } else {
        gameScore = GameScore(0, bestGames.first); // fallback
      }
      score += gameScore.score;
      bestGames.add(gameScore.game);
    }

    return SessionScore(score, bestGames);
  }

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

    penalty += _calculatePairCountPenalty(p1, p2, p3, p4);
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

    final currentCost = _calculatePairCountPenalty(a, b, c, d) +
        _calculateOpponentCountPenalty(a, b, c, d);
    var bestWeightedCost = currentCost + currentRecent * PenaltyWeights.pairRepeat;
    var best = game;
    for (final (p, q, r) in [(c, b, d), (d, b, c)]) {
      if (game.type == MatchType.mixedDoubles &&
          (a.player.gender == p.player.gender ||
              q.player.gender == r.player.gender)) {
        continue;
      }

      final recent = _recentPairWeight(a, p) + _recentPairWeight(q, r);
      if (recent >= currentRecent) continue;

      final cost = _calculatePairCountPenalty(a, p, q, r) +
          _calculateOpponentCountPenalty(a, p, q, r);
      // Allow at most one extra historical pair repetition's worth of cost.
      if (cost > currentCost + PenaltyWeights.pairRepeat) continue;
      final weightedCost = cost + recent * PenaltyWeights.pairRepeat;
      if (weightedCost < bestWeightedCost) {
        bestWeightedCost = weightedCost;
        best = Game(game.type, Team(a.player, p.player), Team(q.player, r.player));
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
      double score = _calculateGamePenalty(
          type, pattern[0], pattern[1], pattern[2], pattern[3]);
      if (score < minScore) {
        minScore = score;
        bestGame = Game(type, Team(pattern[0].player, pattern[1].player),
            Team(pattern[2].player, pattern[3].player));
      }
    }
    return GameScore(minScore, bestGame);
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
            (streak - 1) / (strongRestThreshold - 2);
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
          penalty += count * PenaltyWeights.restTogether;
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
    return (targetTypeCount + 1) / totalMatches;
  }

  double _calculateSameTypeAsPrevious(
      PlayerWithStats player, MatchType matchType) {
    if (player.stats.lastMatchType == matchType) {
      return PenaltyWeights.sameTypeAsPrevious;
    }
    return 0.0;
  }

  double _calculatePairCountPenalty(PlayerWithStats p1, PlayerWithStats p2,
      PlayerWithStats p3, PlayerWithStats p4) {
    var penalty = 0.0;
    penalty +=
        (p1.stats.partnerCounts[p2.player.id] ?? 0) * PenaltyWeights.pairRepeat;
    penalty +=
        (p3.stats.partnerCounts[p4.player.id] ?? 0) * PenaltyWeights.pairRepeat;
    return penalty;
  }

  double _calculateOpponentCountPenalty(PlayerWithStats p1, PlayerWithStats p2,
      PlayerWithStats p3, PlayerWithStats p4) {
    var penalty = 0.0;
    final opponentsA = [p3, p4];

    for (var p in [p1, p2]) {
      for (var opp in opponentsA) {
        penalty += (p.stats.opponentCounts[opp.player.id] ?? 0) *
            PenaltyWeights.opponentRepeat;
      }
    }
    return penalty;
  }
}
