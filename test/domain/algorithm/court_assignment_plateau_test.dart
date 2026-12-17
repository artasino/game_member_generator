import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/search_evaluation_cache.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';

// Custom evaluators run on every proposal, so this provides an uncached
// reference using the exact same scoring rules as production.
class _UncachedEvaluator extends GameEvaluator {}

class _PlateauEvaluator extends GameEvaluator {
  final bool barrier;
  _PlateauEvaluator({this.barrier = false});
  int evaluations = 0;
  late Set<String> originalFirstCourt;

  @override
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
    final firstCourt = selectedMales.take(4).map((p) => p.player.id).toSet();
    if (evaluations++ == 0) originalFirstCourt = firstCourt;
    final moved = firstCourt.difference(originalFirstCourt).length;
    if (barrier && moved == 1) return SessionScore(2, []);
    return SessionScore(moved >= 2 ? 0 : 1, []);
  }
}

class _CycleEvaluator extends GameEvaluator {
  final int restartEvaluation;
  int evaluations = 0;
  late List<String> restartLayout;

  _CycleEvaluator(this.restartEvaluation);

  @override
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
    final layout = selectedMales.map((p) => p.player.id).toList();
    final evaluation = evaluations++;
    if (evaluation == restartEvaluation) restartLayout = layout;
    if (evaluation <= restartEvaluation) return SessionScore(1, []);

    expect(layout, unorderedEquals(restartLayout));
    expect(benchMales, isEmpty);
    final moved = [
      for (var i = 0; i < layout.length; i++)
        if (layout[i] != restartLayout[i]) layout[i],
    ].length;
    return SessionScore(moved == 3 ? 0 : 2, []);
  }
}

List<PlayerWithStats> _players() => [
      for (var i = 0; i < 8; i++)
        PlayerWithStats(
          player: Player(
            id: '$i',
            name: '$i',
            yomigana: '',
            gender: Gender.male,
          ),
          stats: PlayerStats(
            totalMatches: 0,
            totalRests: 0,
            typeCounts: {},
            partnerCounts: {},
            opponentCounts: {},
          ),
        ),
    ];

void main() {
  test('出場者内の位置交換で出場評価を再利用し、休憩者の交代時に破棄する', () {
    final players = _players();
    final cache = SearchEvaluationCache.forFixedPool();
    var calls = 0;
    AttendanceScore evaluate() =>
        (score: (++calls).toDouble(), hasPartners: false);
    final men = players.take(2).toList();
    final women = <PlayerWithStats>[];
    expect(cache.attendance(men, women, evaluate).score, 1);
    expect(cache.attendance(men, women, evaluate).score, 1);
    expect(
        cache.attendance(players.skip(2).toList(), women, evaluate).score, 2);
    expect(cache.attendance(men, women, evaluate).score, 3);
    expect(cache.attendance(men, [...women], evaluate).score, 4);
  });

  test('同じ探索内で同じ順の4人だけを再利用し、次の探索には持ち越さない', () {
    final evaluator = GameEvaluator();
    final roster = _players().take(4).toList();
    SessionScore score(GameEvaluator search, List<PlayerWithStats> players) =>
        search.evaluateSession(
          matchTypes: const [MatchType.maleDoubles],
          selectedMales: players,
          selectedFemales: const [],
          benchMales: const [],
          benchFemales: const [],
        );

    final search = evaluator.forSearch();
    final first = score(search, roster).games.single;
    expect(score(search, [...roster]).games.single, same(first));
    expect(score(search, roster.reversed.toList()).games.single,
        isNot(same(first)));
    final updated = _players().take(4).toList();
    for (final player in updated) {
      for (final other in updated) {
        if (player.id != other.id) player.stats.partnerCounts[other.id] = 1;
      }
    }
    expect(score(evaluator.forSearch(), updated).score,
        greaterThan(score(search, roster).score));
  });

  test('repeated layouts preserve seeded score, court order, and orientation',
      () {
    final players = _players();
    final females = [
      for (final male in players)
        PlayerWithStats(
          player: Player(
            id: 'f${male.id}',
            name: 'f${male.id}',
            yomigana: '',
            gender: Gender.female,
          ),
          stats: male.stats,
        ),
    ];

    for (final seed in [3, 17, 42]) {
      SessionScore assign(GameEvaluator evaluator) =>
          StochasticCourtAssignmentAlgorithm(
            gameEvaluator: evaluator,
            seed: seed,
            iterationBudget: 600,
          ).searchBestAssignment(
            types: const [MatchType.mixedDoubles, MatchType.fixedDoubles],
            mustMales: players.take(2).toList(),
            mustFemales: females.take(2).toList(),
            candidateMales: players.skip(2).toList(),
            candidateFemales: females.skip(2).toList(),
            requiredMale: 4,
            requiredFemale: 4,
            previousMaleSelections: const [
              {'0', '1', '2', '3'}
            ],
          );

      final uncached = assign(_UncachedEvaluator());
      final cached = assign(GameEvaluator());
      expect(uncached.games, hasLength(2));
      expect(cached.score, uncached.score, reason: 'seed $seed');
      expect(
        cached.games.map((game) => game.toJson()),
        uncached.games.map((game) => game.toJson()),
        reason: 'seed $seed',
      );
    }
  });

  test('fixed same-gender courts reward first meetings for lower coverage', () {
    final players = _players();
    final focal = players.first.player;
    players[0] = PlayerWithStats(
      player: focal,
      stats: PlayerStats(
        totalMatches: 3,
        totalRests: 0,
        typeCounts: const {},
        partnerCounts: const {},
        opponentCounts: {'1': 2, '2': 2, '3': 2, '4': 2, '5': 2, '6': 2},
        sameGenderCoverageDeficit: 0.5,
      ),
    );

    SessionScore assign() => StochasticCourtAssignmentAlgorithm(
          gameEvaluator: GameEvaluator(),
          seed: 42,
          iterationBudget: 128,
        ).searchBestAssignment(
          types: const [MatchType.maleDoubles, MatchType.maleDoubles],
          mustMales: players,
          mustFemales: const [],
          candidateMales: const [],
          candidateFemales: const [],
          requiredMale: 8,
          requiredFemale: 0,
        );

    final rewarded = assign();

    expect(
        rewarded.games.map((game) => {
              game.teamA.player1.id,
              game.teamA.player2.id,
              game.teamB.player1.id,
              game.teamB.player2.id,
            }),
        contains(containsAll([focal.id, '7'])));
  });

  test('後半の循環交換で1交換では越えられない局所解を脱出する', () {
    const budget = 400;
    final evaluator = _CycleEvaluator(budget ~/ 2 + 1);
    final algorithm = StochasticCourtAssignmentAlgorithm(
      gameEvaluator: evaluator,
      seed: 42,
      iterationBudget: budget,
    );

    final best = algorithm.searchBestAssignment(
      types: const [MatchType.maleDoubles, MatchType.maleDoubles],
      mustMales: _players(),
      mustFemales: const [],
      candidateMales: const [],
      candidateFemales: const [],
      requiredMale: 8,
      requiredFemale: 0,
    );

    expect(best.score, 0);
    expect(evaluator.evaluations, budget + 1);
  });

  for (final barrier in [false, true]) {
    test(barrier ? '再始動で1交換では越えられない局所解を脱出する' : '同点を経由して配置を改善する', () {
      final originalBudget = AppConfig.loopCount;
      AppConfig.loopCount = barrier ? 1000 : 128;
      addTearDown(() => AppConfig.loopCount = originalBudget);
      final players = _players();
      // 再始動しても同じ局所解に戻ることがある。複数の固定シードで
      // 脱出できること、前半の最良値を失わないことを別々に確認する。
      var escaped = false;
      for (final seed in barrier ? List.generate(10, (i) => i) : [42]) {
        final evaluator = _PlateauEvaluator(barrier: barrier);
        final algorithm = StochasticCourtAssignmentAlgorithm(
          gameEvaluator: evaluator,
          seed: seed,
        );

        final best = algorithm.searchBestAssignment(
          types: const [MatchType.maleDoubles, MatchType.maleDoubles],
          mustMales: players,
          mustFemales: const [],
          candidateMales: const [],
          candidateFemales: const [],
          requiredMale: 8,
          requiredFemale: 0,
        );

        // A single swap can replace at most one member of the first court.
        expect(best.score, lessThanOrEqualTo(1));
        escaped |= best.score == 0;
        expect(evaluator.evaluations, AppConfig.loopCount + 1);
      }
      expect(escaped, isTrue);
    });
  }
}
