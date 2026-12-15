import '../algorithm/balanced_match_algorithm.dart';
import '../algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import '../algorithm/game_evaluator.dart';
import '../entities/court_settings.dart';
import '../entities/game.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';
import '../entities/session.dart';
import 'auto_match_type_service.dart';
import 'player_stats_calculator.dart';

/// Uses short, deterministic assignments to break ties in automatic formats.
class AutoCourtAssignmentPreview {
  final _evaluator = GameEvaluator();
  late final _algorithm = BalancedMatchAlgorithm(
    courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
      gameEvaluator: _evaluator,
      seed: 42,
      iterationBudget: 24,
      rewardCourtOpportunities: false,
    ),
  );

  AutoMatchRecommendation? recommend(
    PlayerStatsPool pool,
    List<Session> history,
    int courts,
    AutoCourtPolicy policy, {
    required Set<String> forcedRestIds,
    required Set<String> specifiedRestIds,
  }) {
    const formats = AutoMatchTypeService();
    final scores = <List<MatchType>, double>{};
    double score(AutoMatchRecommendation option) =>
        scores.putIfAbsent(option.matchTypes, () {
          final games = _assign(pool, option);
          final current = _cost(pool, games);
          final (nextPool, nextRest) = _project(
            pool,
            history,
            games,
            forcedRestIds,
            specifiedRestIds,
          );
          final nextScores = <List<MatchType>, double>{};
          double nextScore(AutoMatchRecommendation option) =>
              nextScores.putIfAbsent(option.matchTypes,
                  () => _cost(nextPool, _assign(nextPool, option)));
          final next = formats.recommend(
            nextPool,
            courts,
            policy,
            forcedRestIds: nextRest,
            compareAssignments: (a, b) => nextScore(a).compareTo(nextScore(b)),
          );
          // Keep the current round more influential than the forecast.
          return current + (next == null ? 0 : nextScore(next) / 2);
        });
    return formats.recommend(
      pool,
      courts,
      policy,
      forcedRestIds: forcedRestIds,
      compareAssignments:
          history.isEmpty ? null : (a, b) => score(a).compareTo(score(b)),
    );
  }

  List<Game> _assign(PlayerStatsPool pool, AutoMatchRecommendation option) =>
      _algorithm.generateMatches(
        matchTypes: option.matchTypes,
        playerPool: pool.filterByIds(option.playerIds),
      );

  double _cost(PlayerStatsPool pool, List<Game> games) {
    final stats = {for (final player in pool.all) player.id: player};
    return games.fold(
      0.0,
      (sum, game) =>
          sum +
          _evaluator.calculateGameDiversityPenalty(game, stats) +
          _evaluator.calculateGameTypePenalty(game, stats),
    );
  }

  (PlayerStatsPool, Set<String>) _project(
    PlayerStatsPool pool,
    List<Session> history,
    List<Game> games,
    Set<String> forcedRestIds,
    Set<String> specifiedRestIds,
  ) {
    final playing = {
      for (final game in games) ...[
        game.teamA.player1.id,
        game.teamA.player2.id,
        game.teamB.player1.id,
        game.teamB.player2.id,
      ],
    };
    final currentPlayers = pool.active.arrived.all;
    final available = {
      for (final player in pool.active.filterAvailable().all)
        player.id: player.player
    };
    final nextRest = {
      for (final id in forcedRestIds.difference(specifiedRestIds))
        if (available[id]?.excludedPartnerId case final partner?)
          if (!specifiedRestIds.contains(partner) &&
              available[partner]?.excludedPartnerId == id)
            partner,
    };
    final projected = Session(
      history.last.index + 1,
      games,
      restingPlayers: [
        for (final player in currentPlayers)
          if (!playing.contains(player.id)) player.player,
      ],
      childcarePlayerIds: forcedRestIds,
    );
    return (
      PlayerStatsCalculator().buildPool(
        allPlayers: [
          for (final player in pool.all)
            if (player.player.isMustRest)
              player.player.copyWith(isMustRest: false)
            else
              player.player,
        ],
        sessions: [...history, projected],
      ),
      nextRest,
    );
  }
}
