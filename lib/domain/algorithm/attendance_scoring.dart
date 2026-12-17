import 'dart:math';

import '../entities/player_with_stats.dart';
import 'automatic_match_constraints.dart';
import 'group_history.dart';
import 'penalty_weights.dart';
import 'session_score.dart' show AttendanceScore;

/// 出場者と休憩者だけで決まる項目。コートの並びには依存しない。
mixin AttendanceScoring {
  AttendanceScore scoreAttendance({
    required List<PlayerWithStats> selectedMales,
    required List<PlayerWithStats> selectedFemales,
    required List<PlayerWithStats> benchMales,
    required List<PlayerWithStats> benchFemales,
    required int requiredMen,
    required int requiredWomen,
    required int courtCount,
    required int? strongRestThreshold,
    required List<Set<String>> previousMaleSelections,
    required List<Set<String>> previousFemaleSelections,
  }) {
    final selected = [...selectedMales, ...selectedFemales];
    if (AutomaticMatchConstraints.rosterError(
              selected.map((p) => p.player),
              courtCount,
            ) !=
            null ||
        selectedMales.length < requiredMen ||
        selectedFemales.length < requiredWomen) {
      return (score: double.infinity, hasPartners: false);
    }

    double score = 0;
    final restThreshold = strongRestThreshold ??
        AttendanceScoring.threshold(
          selectedMales.length +
              selectedFemales.length +
              benchMales.length +
              benchFemales.length,
          courtCount * 4,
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
    score += calculateSessionsFromLastRestPenalty(selected);

    final hasPartners = selected.any((p) =>
        p.player.sameGenderPartnerId != null ||
        p.player.mixedPartnerId != null);
    return (score: score, hasPartners: hasPartners);
  }

  double _calculateIdenticalSelectionPenalty(
    List<PlayerWithStats> selected,
    List<Set<String>> previousSelections,
  ) {
    // rosterError で重複がないことを確認済み。
    for (final prev in previousSelections) {
      if (prev.length == selected.length &&
          selected.every((p) => prev.contains(p.id))) {
        return PenaltyWeights.identicalSelectionPenalty;
      }
    }
    return 0;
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

  static int threshold(int availablePlayers, int slots) {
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
}
