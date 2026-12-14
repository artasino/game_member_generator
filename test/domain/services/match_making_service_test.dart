import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/match_algorithm.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/repository/player_repository/player_repository.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';

class RecordingAlgorithm implements MatchAlgorithm {
  @override
  List<Game> generateMatches({
    required List<MatchType> matchTypes,
    required PlayerStatsPool playerPool,
  }) {
    final players = playerPool.all.map((p) => p.player).toList()
      ..sort((a, b) => a.id.compareTo(b.id));

    final selected = players.sublist(players.length - 4);
    return [
      Game(
        matchTypes.first,
        Team(selected[0], selected[1]),
        Team(selected[2], selected[3]),
      ),
    ];
  }
}

class DuplicatePlayerAlgorithm implements MatchAlgorithm {
  @override
  List<Game> generateMatches({
    required List<MatchType> matchTypes,
    required PlayerStatsPool playerPool,
  }) {
    final players = playerPool.all.map((p) => p.player).toList();
    if (matchTypes.length == 1) {
      final duplicate = Team(players.first, players.first);
      return [Game(matchTypes.single, duplicate, duplicate)];
    }
    return [
      Game(matchTypes[0], Team(players[0], players[1]),
          Team(players[2], players[3])),
      Game(matchTypes[1], Team(players[0], players[4]),
          Team(players[5], players[6])),
    ];
  }
}

class FakePlayerRepository implements PlayerRepository {
  final List<Player> players;

  FakePlayerRepository(this.players);

  @override
  Future<void> add(Player player) async => players.add(player);

  @override
  Future<void> addAll(List<Player> players) async {
    this.players.addAll(players);
  }

  @override
  Future<List<Player>> getActive() async =>
      players.where((p) => p.isActive).toList(growable: false);

  @override
  Future<List<Player>> getAll() async => List<Player>.from(players);

  @override
  Future<void> remove(String id) async =>
      players.removeWhere((p) => p.id == id);

  @override
  Future<void> removeAll(List<String> ids) async {
    final idSet = ids.toSet();
    players.removeWhere((p) => idSet.contains(p.id));
  }

  @override
  Future<void> update(Player player) async {
    final i = players.indexWhere((p) => p.id == player.id);
    if (i != -1) {
      players[i] = player;
    }
  }

  @override
  Future<void> updateAll(List<Player> players) async {
    for (final player in players) {
      await update(player);
    }
  }
}

PlayerWithStats withStats(Player player) {
  return PlayerWithStats(
    player: player,
    stats: PlayerStats(
      totalMatches: 0,
      totalRests: 0,
      typeCounts: {},
      partnerCounts: {},
      opponentCounts: {},
    ),
  );
}

void main() {
  group('MatchMakingService', () {
    test('FD generates four distinct players when all four can play', () async {
      final players = List.generate(
        4,
        (i) => Player(
          id: '$i',
          name: 'P$i',
          yomigana: '',
          gender: i < 2 ? Gender.male : Gender.female,
        ),
      );
      final evaluator = GameEvaluator();
      final service = MatchMakingService(
        BalancedMatchAlgorithm(
          courtAssignmentAlgorithm:
              StochasticCourtAssignmentAlgorithm(gameEvaluator: evaluator),
        ),
        FakePlayerRepository(players),
      );

      final result = await service.generateMatchSession(
        matchTypes: [MatchType.fixedDoubles],
        playerStats: PlayerStatsPool(players.map(withStats).toList()),
      );

      final game = result.games.single;
      expect(game.type, MatchType.fixedDoubles);
      expect([
        game.teamA.player1.id,
        game.teamA.player2.id,
        game.teamB.player1.id,
        game.teamB.player2.id,
      ], unorderedEquals(['0', '1', '2', '3']));
      expect(result.restingPlayers, isEmpty);
    });

    test(
        'FD changes gender allocation when two male players cannot play together',
        () async {
      final players = List.generate(
        5,
        (i) => Player(
          id: '$i',
          name: 'P$i',
          yomigana: '',
          gender: i < 2 ? Gender.male : Gender.female,
          excludedPartnerId: i < 2 ? '${1 - i}' : null,
        ),
      );
      final evaluator = GameEvaluator();
      final service = MatchMakingService(
        BalancedMatchAlgorithm(
          courtAssignmentAlgorithm:
              StochasticCourtAssignmentAlgorithm(gameEvaluator: evaluator),
        ),
        FakePlayerRepository(players),
      );

      final result = await service.generateMatchSession(
        matchTypes: [MatchType.fixedDoubles],
        playerStats: PlayerStatsPool(players.map(withStats).toList()),
      );

      final game = result.games.single;
      final selected = [
        game.teamA.player1,
        game.teamA.player2,
        game.teamB.player1,
        game.teamB.player2,
      ];
      expect(selected.map((p) => p.id).toSet(), hasLength(4));
      expect(selected.where((p) => p.gender == Gender.male), hasLength(1));
      expect(selected.where((p) => p.gender == Gender.female), hasLength(3));
    });

    for (final courts in [1, 2]) {
      test('rejects repeated players in a generated $courts-court round',
          () async {
        final players = List.generate(
          courts * 4,
          (i) =>
              Player(id: '$i', name: 'P$i', yomigana: '', gender: Gender.male),
        );
        final service = MatchMakingService(
          DuplicatePlayerAlgorithm(),
          FakePlayerRepository(players),
        );

        await expectLater(
          service.generateMatchSession(
            matchTypes: List.filled(courts, MatchType.fixedDoubles),
            playerStats: PlayerStatsPool(players.map(withStats).toList()),
          ),
          throwsA(isA<StateError>()),
        );
      });
    }

    test('rejects a unilateral exclusion even when both players are eligible',
        () async {
      final players = List.generate(
        4,
        (i) => Player(
          id: '$i',
          name: 'P$i',
          yomigana: '',
          gender: Gender.male,
          excludedPartnerId: i == 0 ? '3' : null,
        ),
      );
      final service = MatchMakingService(
        RecordingAlgorithm(),
        FakePlayerRepository(players),
      );

      await expectLater(
        service.generateMatchSession(
          matchTypes: [MatchType.maleDoubles],
          playerStats: PlayerStatsPool(players.map(withStats).toList()),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects a fixed pair split across teams of its assigned type',
        () async {
      final players = List.generate(
        4,
        (i) => Player(
          id: '$i',
          name: 'P$i',
          yomigana: '',
          gender: Gender.male,
          sameGenderPartnerId: i == 0 ? '3' : (i == 3 ? '0' : null),
        ),
      );
      final service = MatchMakingService(
        RecordingAlgorithm(),
        FakePlayerRepository(players),
      );

      await expectLater(
        service.generateMatchSession(
          matchTypes: [MatchType.maleDoubles],
          playerStats: PlayerStatsPool(players.map(withStats).toList()),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('非アクティブを除外したプールで生成し、未出場のアクティブを休憩にする', () async {
      const p1 =
          Player(id: '1', name: 'P1', yomigana: 'p1', gender: Gender.male);
      const p2 =
          Player(id: '2', name: 'P2', yomigana: 'p2', gender: Gender.male);
      const p3 =
          Player(id: '3', name: 'P3', yomigana: 'p3', gender: Gender.male);
      const p4 =
          Player(id: '4', name: 'P4', yomigana: 'p4', gender: Gender.male);
      const p5 =
          Player(id: '5', name: 'P5', yomigana: 'p5', gender: Gender.male);
      const p6 = Player(
        id: '6',
        name: 'P6',
        yomigana: 'p6',
        gender: Gender.male,
        isActive: false,
      );

      final repository = FakePlayerRepository([p1, p2, p3, p4, p5, p6]);
      final algorithm = RecordingAlgorithm();
      final service = MatchMakingService(algorithm, repository);

      final playerStats = PlayerStatsPool([
        withStats(p1),
        withStats(p2),
        withStats(p3),
        withStats(p4),
        withStats(p5),
        withStats(p6),
      ]);

      final result = await service.generateMatchSession(
        matchTypes: [MatchType.maleDoubles],
        playerStats: playerStats,
      );

      final playingIds = [
        result.games.first.teamA.player1.id,
        result.games.first.teamA.player2.id,
        result.games.first.teamB.player1.id,
        result.games.first.teamB.player2.id,
      ]..sort();

      expect(result.games, hasLength(1));
      expect(playingIds, ['2', '3', '4', '5']);
      expect(result.restingPlayers.map((p) => p.id), ['1']);
    });
  });
}
