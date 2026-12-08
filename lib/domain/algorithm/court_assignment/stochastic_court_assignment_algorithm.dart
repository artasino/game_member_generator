import 'dart:developer' as dev;
import 'dart:math';

import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';

class StochasticCourtAssignmentAlgorithm implements CourtAssignmentAlgorithm {
  static const _maxEqualPositionSwaps = 8;

  final GameEvaluator gameEvaluator;

  final int? seed;

  StochasticCourtAssignmentAlgorithm({required this.gameEvaluator, this.seed});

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
    final loopCount = AppConfig.loopCount;
    final strongRestThreshold = GameEvaluator.strongRestThreshold(
      availablePlayerCount ??
          mustMales.length +
              mustFemales.length +
              candidateMales.length +
              candidateFemales.length,
      types.length * 4,
    );

    var state = AlgorithmsState.initial(
      random: Random(seed),
      mustMales: mustMales,
      candidateMales: candidateMales,
      requiredMale: requiredMale,
      mustFemales: mustFemales,
      candidateFemales: candidateFemales,
      requiredFemale: requiredFemale,
    );

    SessionScore bestSession = _evaluate(state, types, previousMaleSelections,
        previousFemaleSelections, strongRestThreshold);

    var bestState = state;
    var equalPositionSwaps = 0;
    for (int i = 0; i < loopCount; i++) {
      final newState = state.copyWithSwap();
      final nextScore = _evaluate(newState, types, previousMaleSelections,
          previousFemaleSelections, strongRestThreshold);

      if (nextScore.score < bestSession.score) {
        bestSession = nextScore;
        bestState = state = newState;
        equalPositionSwaps = 0;
        dev.log('Best score: ${bestSession.score.toStringAsFixed(2)} at $i',
            name: "stochastic_algo");
      } else if (nextScore.score == bestSession.score &&
          state.isPositionSwap(newState)) {
        // Walk across equal layouts without changing the selected roster.
        state = newState;
        if (++equalPositionSwaps == _maxEqualPositionSwaps) {
          state = bestState;
          equalPositionSwaps = 0;
        }
      }
    }
    final selected = {
      for (final player in [
        ...bestState.selectedMales,
        ...bestState.selectedFemales
      ])
        player.player.id: player,
    };
    final games = [
      for (final game in bestSession.games)
        gameEvaluator.preferRecentPartnerVariety(game, selected),
    ];
    return SessionScore(bestSession.score, games);
  }

  SessionScore _evaluate(
    AlgorithmsState state,
    List<MatchType> types,
    List<Set<String>> prevMales,
    List<Set<String>> prevFemales,
    int strongRestThreshold,
  ) {
    return gameEvaluator.evaluateSession(
      matchTypes: types,
      selectedMales: state.selectedMales,
      benchMales: state.benchMales,
      selectedFemales: state.selectedFemales,
      benchFemales: state.benchFemales,
      strongRestThreshold: strongRestThreshold,
      previousMaleSelections: prevMales,
      previousFemaleSelections: prevFemales,
    );
  }
}

class AlgorithmsState {
  final Random _random;
  final List<PlayerWithStats> selectedMales;
  final List<PlayerWithStats> benchMales;
  final List<PlayerWithStats> candidateMales;
  final List<PlayerWithStats> selectedFemales;
  final List<PlayerWithStats> benchFemales;
  final List<PlayerWithStats> candidateFemales;

  AlgorithmsState({
    required Random random,
    required this.selectedMales,
    required this.benchMales,
    required this.candidateMales,
    required this.selectedFemales,
    required this.benchFemales,
    required this.candidateFemales,
  }) : _random = random;

  factory AlgorithmsState.initial({
    required Random random,
    required List<PlayerWithStats> mustMales,
    required List<PlayerWithStats> candidateMales,
    required int requiredMale,
    required List<PlayerWithStats> mustFemales,
    required List<PlayerWithStats> candidateFemales,
    required int requiredFemale,
  }) {
    final sMales =
        _pickCourtMembers(mustMales, candidateMales, requiredMale, random);
    final sFemales = _pickCourtMembers(
        mustFemales, candidateFemales, requiredFemale, random);

    return AlgorithmsState(
      random: random,
      selectedMales: sMales,
      benchMales: candidateMales.where((p) => !sMales.contains(p)).toList(),
      candidateMales: candidateMales,
      selectedFemales: sFemales,
      benchFemales:
          candidateFemales.where((p) => !sFemales.contains(p)).toList(),
      candidateFemales: candidateFemales,
    );
  }

  static List<PlayerWithStats> _pickCourtMembers(
    List<PlayerWithStats> must,
    List<PlayerWithStats> candidates,
    int requiredCount,
    Random random,
  ) {
    final picked = List<PlayerWithStats>.from(must);
    final needed = requiredCount - picked.length;
    if (needed <= 0) return picked;

    final sortedCandidates = List<PlayerWithStats>.from(candidates);
    // 偏りを防ぐためにまずシャッフル
    sortedCandidates.shuffle(random);
    // 「前の休みからの試合間隔」が短い順（sessionsSinceLastRestが小さい＝直近で休んだ人）にソート
    sortedCandidates.sort((a, b) =>
        a.stats.sessionsSinceLastRest.compareTo(b.stats.sessionsSinceLastRest));

    picked.addAll(sortedCandidates.take(needed));
    return picked;
  }

  bool isPositionSwap(AlgorithmsState next) =>
      identical(benchMales, next.benchMales) &&
      identical(benchFemales, next.benchFemales) &&
      (!identical(selectedMales, next.selectedMales) ||
          !identical(selectedFemales, next.selectedFemales));

  AlgorithmsState copyWithSwap() {
    final isMale = _random.nextBool();
    final benchSwapProb = 0.2;

    if (_random.nextDouble() < benchSwapProb) {
      return _swapWithBench(isMale);
    } else {
      return _swapPositions(isMale);
    }
  }

  AlgorithmsState _swapWithBench(bool isMale) {
    if (isMale) {
      final (newSelected, newBench) =
          _doSwapWithBench(selectedMales, benchMales, candidateMales);
      return _copy(sMales: newSelected, bMales: newBench);
    } else {
      final (newSelected, newBench) =
          _doSwapWithBench(selectedFemales, benchFemales, candidateFemales);
      return _copy(sFemales: newSelected, bFemales: newBench);
    }
  }

  (List<PlayerWithStats>, List<PlayerWithStats>) _doSwapWithBench(
      List<PlayerWithStats> selected,
      List<PlayerWithStats> bench,
      List<PlayerWithStats> candidates) {
    if (bench.isEmpty) return (selected, bench);

    final candidateSet = candidates.toSet();
    final indices = [
      for (int i = 0; i < selected.length; i++)
        if (candidateSet.contains(selected[i])) i
    ];
    if (indices.isEmpty) return (selected, bench);

    final resSelected = List<PlayerWithStats>.from(selected);
    final resBench = List<PlayerWithStats>.from(bench);

    final sIdx = indices[_random.nextInt(indices.length)];
    final bIdx = _random.nextInt(resBench.length);

    final temp = resSelected[sIdx];
    resSelected[sIdx] = resBench[bIdx];
    resBench[bIdx] = temp;

    return (resSelected, resBench);
  }

  AlgorithmsState _swapPositions(bool isMale) {
    if (isMale) {
      return _copy(sMales: _doSwapPositions(selectedMales));
    } else {
      return _copy(sFemales: _doSwapPositions(selectedFemales));
    }
  }

  List<PlayerWithStats> _doSwapPositions(List<PlayerWithStats> list) {
    if (list.length < 2) return list;
    final res = List<PlayerWithStats>.from(list);
    int i1 = _random.nextInt(res.length);
    int i2 = (i1 + 1 + _random.nextInt(res.length - 1)) % res.length;
    final temp = res[i1];
    res[i1] = res[i2];
    res[i2] = temp;
    return res;
  }

  AlgorithmsState _copy({
    List<PlayerWithStats>? sMales,
    List<PlayerWithStats>? bMales,
    List<PlayerWithStats>? sFemales,
    List<PlayerWithStats>? bFemales,
  }) {
    return AlgorithmsState(
      random: _random,
      selectedMales: sMales ?? selectedMales,
      benchMales: bMales ?? benchMales,
      candidateMales: candidateMales,
      selectedFemales: sFemales ?? selectedFemales,
      benchFemales: bFemales ?? benchFemales,
      candidateFemales: candidateFemales,
    );
  }
}
