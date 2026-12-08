// ベンチマーク結果を標準出力に書き出すため print を使う。
// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

List<Player> _roster(int men, int women, {required bool restricted}) => [
      for (final (prefix, gender, count) in [
        ('m', Gender.male, men),
        ('f', Gender.female, women),
      ])
        for (var i = 0; i < count; i++)
          Player(
            id: '$prefix$i',
            name: '$prefix$i',
            yomigana: '',
            gender: gender,
            excludedPartnerId: restricted && i == 0
                ? gender == Gender.male
                    ? 'f0'
                    : 'm0'
                : null,
          ),
    ];

List<Player> _players(Game game) => [
      game.teamA.player1,
      game.teamA.player2,
      game.teamB.player1,
      game.teamB.player2,
    ];

List<Session> _history(List<Player> roster, List<int> courtCounts) {
  final men = roster.where((p) => p.gender == Gender.male).toList();
  final women = roster.where((p) => p.gender == Gender.female).toList();
  return [
    for (final (round, courts) in courtCounts.indexed)
      (() {
        final selectedMen = List.generate(
          courts * 2,
          (i) => men[(round * 2 + i) % men.length],
        );
        final excluded = selectedMen.map((player) => player.excludedPartnerId);
        final eligibleWomen =
            women.where((player) => !excluded.contains(player.id)).toList();
        final selectedWomen = List.generate(
          courts * 2,
          (i) => eligibleWomen[(round * 2 + i) % eligibleWomen.length],
        );
        final selectedIds = {
          for (final player in [...selectedMen, ...selectedWomen]) player.id,
        };
        return Session(
          round + 1,
          [
            for (var i = 0; i < courts * 2; i += 2)
              Game(
                MatchType.mixedDoubles,
                Team(selectedMen[i], selectedWomen[i]),
                Team(selectedMen[i + 1], selectedWomen[i + 1]),
              ),
          ],
          restingPlayers: roster
              .where((player) => !selectedIds.contains(player.id))
              .toList(),
        );
      })(),
  ];
}

void main() {
  const budget = 10000;
  const seeds = [11, 23, 37];
  const mixed = MatchType.mixedDoubles;
  for (final (name, men, women, restricted, previousCourts, nextTypes) in [
    ('alternating-courts', 6, 6, false, [1, 2, 1, 2, 1], [mixed, mixed]),
    (
      'uneven-gender-ratio',
      9,
      5,
      false,
      [2, 2, 2, 2, 2],
      [MatchType.maleDoubles, mixed],
    ),
    ('simultaneous-restriction', 7, 6, true, [1, 2, 1, 2, 1], [mixed, mixed]),
  ]) {
    test(name, () {
      final oldBudget = AppConfig.loopCount;
      AppConfig.loopCount = budget;
      addTearDown(() => AppConfig.loopCount = oldBudget);
      final roster = _roster(men, women, restricted: restricted);
      final history = _history(roster, previousCourts);
      final stats = PlayerStatsCalculator().buildPool(
        allPlayers: roster,
        sessions: history,
      );

      final recentHistory = history.sublist(max(0, history.length - 3));
      final recentStats = PlayerStatsCalculator().buildPool(
        allPlayers: roster,
        sessions: recentHistory,
      );

      for (final seed in seeds) {
        final algorithm = BalancedMatchAlgorithm(
          courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
            gameEvaluator: GameEvaluator(),
            seed: seed,
          ),
        );
        final stopwatch = Stopwatch()..start();
        final games = algorithm.generateMatches(
          matchTypes: nextTypes,
          playerPool: stats,
        );
        stopwatch.stop();
        final selected = games.expand(_players).map((p) => p.id).toSet();
        expect(games.map((game) => game.type), nextTypes);
        expect(selected.length, nextTypes.length * 4);
        expect(
          roster.any(
            (p) =>
                selected.contains(p.id) &&
                selected.contains(p.excludedPartnerId),
          ),
          isFalse,
        );

        final resting = roster.where((p) => !selected.contains(p.id));
        final streaks = [
          for (final player in resting)
            stats.getPlayer(player.id).stats.consecutiveRests + 1,
        ];
        double average(Gender gender) =>
            stats.all.where((p) => p.player.gender == gender).fold<int>(
                  0,
                  (sum, p) =>
                      sum +
                      p.stats.totalMatches +
                      (selected.contains(p.player.id) ? 1 : 0),
                ) /
            (gender == Gender.male ? men : women);

        (int, int) repeats(PlayerStatsPool pool) {
          var pairs = 0;
          var opponents = 0;
          for (final game in games) {
            final [a, b, c, d] = _players(game);
            pairs += (pool.getPlayer(a.id).stats.partnerCounts[b.id] ?? 0) +
                (pool.getPlayer(c.id).stats.partnerCounts[d.id] ?? 0);
            for (final teammate in [a, b]) {
              final counts = pool.getPlayer(teammate.id).stats.opponentCounts;
              opponents += (counts[c.id] ?? 0) + (counts[d.id] ?? 0);
            }
          }
          return (pairs, opponents);
        }

        int sameFourRepeats(List<Session> sessions) {
          final currentRosters = [
            for (final game in games) _players(game).map((p) => p.id).toSet(),
          ];
          return sessions.expand((session) => session.games).where((game) {
            final ids = _players(game).map((p) => p.id);
            return currentRosters.any((roster) => ids.every(roster.contains));
          }).length;
        }

        final (pairs, opponents) = repeats(stats);
        final (recentPairs, recentOpponents) = repeats(recentStats);
        final measurement = {
          'scenario': name,
          'seed': seed,
          'iterations': budget,
          'longestRestStreak': streaks.fold(0, max),
          'multipleRestCount': streaks.where((streak) => streak >= 2).length,
          'genderAverageGap':
              (average(Gender.male) - average(Gender.female)).abs(),
          'pairRepeats': pairs,
          'opponentRepeats': opponents,
          'sameFourRepeats': sameFourRepeats(history),
          'recentPairRepeats': recentPairs,
          'recentOpponentRepeats': recentOpponents,
          'recentSameFourRepeats': sameFourRepeats(recentHistory),
          'generationUs': stopwatch.elapsedMicroseconds,
        };
        print('MATCHMAKING_BENCHMARK ${jsonEncode(measurement)}');
      }
    });
  }
}
