import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';
import 'package:game_member_generator/domain/algorithm/search_evaluation_cache.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';

class StochasticCourtAssignmentAlgorithm
    implements SlicedCourtAssignmentAlgorithm {
  static const _maxEqualPositionSwaps = 8;

  /// [searchBestAssignmentInSlices] で [pause] を挟むまでに続けて計算する時間。
  ///
  /// 回数で区切ると、速い端末では計算よりも [pause] の待ち時間のほうが長くなる
  /// （ブラウザでは1回の待ちが十数ミリ秒かかる）。時間で区切り、画面の更新は
  /// 2フレームに1回程度にとどめる。
  static const defaultSliceBudget = Duration(milliseconds: 30);

  final GameEvaluator gameEvaluator;

  final int? seed;

  final int? iterationBudget;

  /// [defaultSliceBudget] を参照。
  final Duration sliceBudget;

  /// Observes candidates when running the opt-in debug benchmark.
  final void Function(SessionScore, double, Map<String, double> Function())?
      onDebugScore;

  StochasticCourtAssignmentAlgorithm({
    required this.gameEvaluator,
    this.seed,
    this.iterationBudget,
    this.onDebugScore,
    this.sliceBudget = defaultSliceBudget,
  });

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
    final search = _startSearch(
      types: types,
      mustMales: mustMales,
      mustFemales: mustFemales,
      candidateMales: candidateMales,
      candidateFemales: candidateFemales,
      requiredMale: requiredMale,
      requiredFemale: requiredFemale,
      availablePlayerCount: availablePlayerCount,
      previousMaleSelections: previousMaleSelections,
      previousFemaleSelections: previousFemaleSelections,
    );
    for (var i = 0; i < search.loopCount; i++) {
      search.step(i);
    }
    return _finish(search);
  }

  @override
  Future<SessionScore> searchBestAssignmentInSlices({
    required List<MatchType> types,
    required List<PlayerWithStats> mustMales,
    required List<PlayerWithStats> mustFemales,
    required List<PlayerWithStats> candidateMales,
    required List<PlayerWithStats> candidateFemales,
    required int requiredMale,
    required int requiredFemale,
    required Future<void> Function() pause,
    int? availablePlayerCount,
    List<Set<String>> previousMaleSelections = const [],
    List<Set<String>> previousFemaleSelections = const [],
  }) async {
    final search = _startSearch(
      types: types,
      mustMales: mustMales,
      mustFemales: mustFemales,
      candidateMales: candidateMales,
      candidateFemales: candidateFemales,
      requiredMale: requiredMale,
      requiredFemale: requiredFemale,
      availablePlayerCount: availablePlayerCount,
      previousMaleSelections: previousMaleSelections,
      previousFemaleSelections: previousFemaleSelections,
    );
    // 乱数の使い方は同期版と同じなので、同じ seed なら結果も同じになる。
    final slice = Stopwatch()..start();
    for (var i = 0; i < search.loopCount; i++) {
      search.step(i);
      if (slice.elapsed >= sliceBudget && i + 1 < search.loopCount) {
        await pause();
        slice.reset();
      }
    }
    return _finish(search);
  }

  _StochasticSearch _startSearch({
    required List<MatchType> types,
    required List<PlayerWithStats> mustMales,
    required List<PlayerWithStats> mustFemales,
    required List<PlayerWithStats> candidateMales,
    required List<PlayerWithStats> candidateFemales,
    required int requiredMale,
    required int requiredFemale,
    required int? availablePlayerCount,
    required List<Set<String>> previousMaleSelections,
    required List<Set<String>> previousFemaleSelections,
  }) {
    final strongRestThreshold = GameEvaluator.strongRestThreshold(
      availablePlayerCount ??
          mustMales.length +
              mustFemales.length +
              candidateMales.length +
              candidateFemales.length,
      types.length * 4,
    );

    final random = Random(seed);
    AlgorithmsState start() => AlgorithmsState.initial(
          random: random,
          mustMales: mustMales,
          candidateMales: candidateMales,
          requiredMale: requiredMale,
          mustFemales: mustFemales,
          candidateFemales: candidateFemales,
          requiredFemale: requiredFemale,
        );

    final cache = SearchEvaluationCache.forFixedPool();
    final evaluator = gameEvaluator.forSearch(cache);
    return _StochasticSearch(
      loopCount: iterationBudget ?? AppConfig.loopCount,
      cache: cache,
      evaluate: (state) => _evaluate(
          evaluator,
          state,
          types,
          previousMaleSelections,
          previousFemaleSelections,
          strongRestThreshold),
      initial: start(),
      restart: () => start().shuffled(),
    );
  }

  SessionScore _finish(_StochasticSearch search) {
    if (kDebugMode && SearchEvaluationCache.profile) {
      final cache = search.cache;
      debugPrintSynchronously('SEARCH_PROFILE ${jsonEncode({
            'iterations': search.loopCount,
            'bestIteration': search.bestIteration,
            'improvements': search.improvements,
            'unchangedCourts': cache.unchanged,
            'cachedCourts': cache.hits,
            'evaluatedCourts': cache.evaluated,
            'reusedAttendance': cache.reusedAttendance,
          })}');
    }
    final bestState = search.bestState;
    final selected = {
      for (final player in [
        ...bestState.selectedMales,
        ...bestState.selectedFemales
      ])
        player.player.id: player,
    };
    final games = [
      for (final game in search.bestSession.games)
        gameEvaluator.preferRecentPartnerVariety(game, selected),
    ];
    return SessionScore(search.bestSession.score, games);
  }

  SessionScore _evaluate(
    GameEvaluator evaluator,
    AlgorithmsState state,
    List<MatchType> types,
    List<Set<String>> prevMales,
    List<Set<String>> prevFemales,
    int strongRestThreshold,
  ) {
    final result = evaluator.evaluateSession(
      matchTypes: types,
      selectedMales: state.selectedMales,
      benchMales: state.benchMales,
      selectedFemales: state.selectedFemales,
      benchFemales: state.benchFemales,
      strongRestThreshold: strongRestThreshold,
      previousMaleSelections: prevMales,
      previousFemaleSelections: prevFemales,
    );
    if (kDebugMode &&
        const bool.fromEnvironment('COURT_SCORE_DEBUG') &&
        result.games.isNotEmpty) {
      onDebugScore?.call(result, result.score, () {
        final fixedRoster = {
          for (final p in [...state.selectedMales, ...state.selectedFemales])
            p.id: p
        };
        final costs = <String, double>{};
        for (final game in result.games) {
          for (final entry
              in gameEvaluator.courtSearchCosts(game, fixedRoster).entries) {
            costs.update(entry.key, (value) => value + entry.value,
                ifAbsent: () => entry.value);
          }
        }
        final courtTotal = costs.values.fold(0.0, (sum, cost) => sum + cost);
        return {
          ...costs,
          'selectionAndRest': result.score - courtTotal,
        };
      });
    }
    return result;
  }
}

/// 確率的な探索の途中状態。1回ずつ進められるので、途中で区切って再開できる。
class _StochasticSearch {
  static const _cycleInterval = 16;

  _StochasticSearch({
    required this.loopCount,
    required this.cache,
    required SessionScore Function(AlgorithmsState) evaluate,
    required AlgorithmsState initial,
    required this.restart,
  })  : _evaluate = evaluate,
        _state = initial,
        _localState = initial,
        bestState = initial,
        bestSession = evaluate(initial) {
    _localBest = bestSession;
  }

  final AlgorithmsState Function() restart;
  late SessionScore _localBest;
  AlgorithmsState _localState;

  final SearchEvaluationCache cache;
  int bestIteration = 0;
  int improvements = 0;
  final int loopCount;
  final SessionScore Function(AlgorithmsState) _evaluate;
  AlgorithmsState _state;
  AlgorithmsState bestState;
  SessionScore bestSession;
  int _equalPositionSwaps = 0;
  int _stepsSinceImprovement = 0;

  void step(int i) {
    // 再初期化も1評価として数え、同期・分割実行で同じ予算を使う。
    final restarting = loopCount >= 400 && i == loopCount ~/ 2;
    _stepsSinceImprovement++;
    final tryCycle = loopCount >= 400 &&
        i > loopCount ~/ 2 &&
        _stepsSinceImprovement % _cycleInterval == 0;
    final newState =
        restarting ? restart() : _state.copyWithSwap(tryCycle: tryCycle);
    final nextScore = _evaluate(newState);

    if (restarting || nextScore.score < _localBest.score) {
      _stepsSinceImprovement = 0;
      _localBest = nextScore;
      _localState = _state = newState;
      _equalPositionSwaps = 0;
      if (nextScore.score >= bestSession.score) return;
      if (SearchEvaluationCache.profile) {
        bestIteration = i + 1;
        improvements++;
      }
      bestSession = nextScore;
      bestState = newState;
      dev.log('Best score: ${bestSession.score.toStringAsFixed(2)} at $i',
          name: "stochastic_algo");
    } else if (nextScore.score == _localBest.score &&
        _state.isPositionSwap(newState)) {
      // Walk across equal layouts without changing the selected roster.
      _state = newState;
      if (++_equalPositionSwaps ==
          StochasticCourtAssignmentAlgorithm._maxEqualPositionSwaps) {
        _state = _localState;
        _equalPositionSwaps = 0;
      }
    }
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

  AlgorithmsState shuffled() => _copy(
        sMales: [...selectedMales]..shuffle(_random),
        sFemales: [...selectedFemales]..shuffle(_random),
      );

  bool isPositionSwap(AlgorithmsState next) =>
      identical(benchMales, next.benchMales) &&
      identical(benchFemales, next.benchFemales) &&
      (!identical(selectedMales, next.selectedMales) ||
          !identical(selectedFemales, next.selectedFemales));

  AlgorithmsState copyWithSwap({bool tryCycle = false}) {
    if (tryCycle) {
      final canCycleMales = selectedMales.length >= 3;
      final canCycleFemales = selectedFemales.length >= 3;
      if (canCycleMales && (!canCycleFemales || _random.nextBool())) {
        return _copy(sMales: _cyclePositions(selectedMales));
      }
      if (canCycleFemales) {
        return _copy(sFemales: _cyclePositions(selectedFemales));
      }
    }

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

  List<PlayerWithStats> _cyclePositions(List<PlayerWithStats> selected) {
    final length = selected.length;
    final first = _random.nextInt(length);
    final secondOffset = 1 + _random.nextInt(length - 1);
    var thirdOffset = 1 + _random.nextInt(length - 2);
    if (thirdOffset >= secondOffset) thirdOffset++;
    final second = (first + secondOffset) % length;
    final third = (first + thirdOffset) % length;

    return List<PlayerWithStats>.of(selected)
      ..[first] = selected[third]
      ..[second] = selected[first]
      ..[third] = selected[second];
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
