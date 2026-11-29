import 'package:game_member_generator/domain/algorithm/court_assignment/court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/penalty_weights.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';

import '../game_evaluator.dart';

class BestForceCourtAssignmentAlgorithm implements CourtAssignmentAlgorithm {
  GameEvaluator gameEvaluator;

  BestForceCourtAssignmentAlgorithm({required this.gameEvaluator});

  @override
  SessionScore searchBestAssignment({
    required List<MatchType> types,
    required List<PlayerWithStats> mustMales,
    required List<PlayerWithStats> mustFemales,
    required List<PlayerWithStats> candidateMales,
    required List<PlayerWithStats> candidateFemales,
    required int requiredMale,
    required int requiredFemale,
    int? availablePlayerCount,
    List<Set<String>> previousMaleSelections = const [],
    List<Set<String>> previousFemaleSelections = const [],
  }) {
    final strongRestThreshold = GameEvaluator.strongRestThreshold(
      availablePlayerCount ??
          mustMales.length +
              mustFemales.length +
              candidateMales.length +
              candidateFemales.length,
      types.length * 4,
    );
    final neededMale = requiredMale - mustMales.length;
    final neededFemale = requiredFemale - mustFemales.length;

    final maleCombos = neededMale <= 0
        ? <List<PlayerWithStats>>[[]]
        : _getCombinations(candidateMales, neededMale);
    final femaleCombos = neededFemale <= 0
        ? <List<PlayerWithStats>>[[]]
        : _getCombinations(candidateFemales, neededFemale);

    SessionScore? best;
    for (final maleCombo in maleCombos) {
      final selectedMales = [...mustMales, ...maleCombo];
      final selectedMaleIds = selectedMales.map((p) => p.player.id).toSet();
      final benchMales = candidateMales
          .where((p) => !selectedMaleIds.contains(p.player.id))
          .toList();

      for (final femaleCombo in femaleCombos) {
        final selectedFemales = [...mustFemales, ...femaleCombo];
        final selectedFemaleIds =
            selectedFemales.map((p) => p.player.id).toSet();
        final benchFemales = candidateFemales
            .where((p) => !selectedFemaleIds.contains(p.player.id))
            .toList();

        var selectionPenalty = 0.0;
        selectionPenalty += _calculateIdenticalSelectionPenalty(
          selectedMales,
          previousMaleSelections,
        );
        selectionPenalty += _calculateIdenticalSelectionPenalty(
          selectedFemales,
          previousFemaleSelections,
        );
        selectionPenalty +=
            gameEvaluator.calculateRestTogetherPenalty(benchMales);
        selectionPenalty +=
            gameEvaluator.calculateRestTogetherPenalty(benchFemales);
        selectionPenalty += gameEvaluator.calculateConsecutiveRestPenalty(
          benchMales,
          strongRestThreshold: strongRestThreshold,
        );
        selectionPenalty += gameEvaluator.calculateConsecutiveRestPenalty(
          benchFemales,
          strongRestThreshold: strongRestThreshold,
        );
        selectionPenalty += gameEvaluator.calculateSessionsFromLastRestPenalty(
            [...selectedMales, ...selectedFemales]);

        final gameScore =
            _recurseAssignment(types, 0, selectedMales, selectedFemales);
        final total =
            SessionScore(gameScore.score + selectionPenalty, gameScore.games);

        if (best == null || total.score < best.score) {
          best = total;
        }
      }
    }

    return best ?? SessionScore(double.infinity, const []);
  }

  double _calculateIdenticalSelectionPenalty(
    List<PlayerWithStats> selected,
    List<Set<String>> previousSelections,
  ) {
    if (previousSelections.isEmpty) return 0.0;
    final currentIds = selected.map((p) => p.player.id).toSet();
    for (final prev in previousSelections) {
      if (prev.length == currentIds.length && prev.every(currentIds.contains)) {
        return PenaltyWeights.identicalSelectionPenalty;
      }
    }
    return 0.0;
  }

  /// 再帰的にすべてのコートへのプレイヤーの割り振りを試す
  SessionScore _recurseAssignment(
    List<MatchType> types,
    int typeIndex,
    List<PlayerWithStats> males,
    List<PlayerWithStats> females,
  ) {
    if (typeIndex >= types.length) {
      return SessionScore(0, []);
    }

    final type = types[typeIndex];
    double bestScore = double.infinity;
    List<Game> bestGames = [];

    if (type == MatchType.maleDoubles) {
      final combos = _getCombinations(males, 4);
      for (final selected in combos) {
        final remaining = males.where((m) => !selected.contains(m)).toList();
        final gameScore = gameEvaluator.getBestGameForFour(type, selected);
        final next =
            _recurseAssignment(types, typeIndex + 1, remaining, females);
        if (gameScore.score + next.score < bestScore) {
          bestScore = gameScore.score + next.score;
          bestGames = [gameScore.game, ...next.games];
        }
      }
    } else if (type == MatchType.femaleDoubles) {
      final combos = _getCombinations(females, 4);
      for (final selected in combos) {
        final remaining = females.where((f) => !selected.contains(f)).toList();
        final gameScore = gameEvaluator.getBestGameForFour(type, selected);
        final next = _recurseAssignment(types, typeIndex + 1, males, remaining);
        if (gameScore.score + next.score < bestScore) {
          bestScore = gameScore.score + next.score;
          bestGames = [gameScore.game, ...next.games];
        }
      }
    } else if (type == MatchType.fixedDoubles) {
      final combined = [...males, ...females];
      final combos = _getCombinations(combined, 4);
      for (final selected in combos) {
        final selectedIds = selected.map((p) => p.player.id).toSet();
        final remM =
            males.where((m) => !selectedIds.contains(m.player.id)).toList();
        final remF =
            females.where((f) => !selectedIds.contains(f.player.id)).toList();
        final gameScore = gameEvaluator.getBestGameForFour(type, selected);
        final next = _recurseAssignment(types, typeIndex + 1, remM, remF);
        if (gameScore.score + next.score < bestScore) {
          bestScore = gameScore.score + next.score;
          bestGames = [gameScore.game, ...next.games];
        }
      }
    } else {
      // 混合ダブルス
      final mCombos = _getCombinations(males, 2);
      final fCombos = _getCombinations(females, 2);
      for (final selectedM in mCombos) {
        final remainingM = males.where((m) => !selectedM.contains(m)).toList();
        for (final selectedF in fCombos) {
          final remainingF =
              females.where((f) => !selectedF.contains(f)).toList();
          final gameScore =
              gameEvaluator.getBestMixedGame(type, selectedM, selectedF);
          final next =
              _recurseAssignment(types, typeIndex + 1, remainingM, remainingF);
          if (gameScore.score + next.score < bestScore) {
            bestScore = gameScore.score + next.score;
            bestGames = [gameScore.game, ...next.games];
          }
        }
      }
    }

    return SessionScore(bestScore, bestGames);
  }

  List<List<T>> _getCombinations<T>(List<T> items, int n) {
    if (n <= 0) return [[]];
    if (items.isEmpty) return [];
    final result = <List<T>>[];
    for (int i = 0; i <= items.length - n; i++) {
      final first = items[i];
      for (final combo in _getCombinations(items.sublist(i + 1), n - 1)) {
        result.add([first, ...combo]);
      }
    }
    return result;
  }
}
