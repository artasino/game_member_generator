import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/match_algorithm.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/repository/court_settings_repository.dart';
import 'package:game_member_generator/domain/repository/player_repository/player_repository.dart';
import 'package:game_member_generator/domain/repository/session_repository/session_history_repository.dart';
import 'package:game_member_generator/domain/services/auto_match_type_service.dart';
import 'package:game_member_generator/domain/services/match_generation_planner.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';
import 'package:game_member_generator/presentation/notifiers/session_notifier.dart';

// モッククラスの定義
class MockSessionHistoryRepository implements SessionHistoryRepository {
  List<Session> sessions = [];
  bool failWrites = false;

  @override
  Future<List<Session>> getAll() async => sessions;

  @override
  Future<void> add(Session session) async => sessions.add(session);

  @override
  Future<void> update(Session session) async {
    if (failWrites) throw StateError('write failed');
    final index = sessions.indexWhere((s) => s.index == session.index);
    if (index != -1) sessions[index] = session;
  }

  @override
  Future<void> clear() async => sessions.clear();

  @override
  Future<void> replaceAll(List<Session> next) async {
    if (failWrites) throw StateError('write failed');
    sessions = List.of(next);
  }

  @override
  Future<void> delete(int sessionIndex) async {
    sessions.removeWhere((s) => s.index == sessionIndex);
  }
}

class MockCourtSettingsRepository implements CourtSettingsRepository {
  CourtSettings settings = CourtSettings([MatchType.maleDoubles]);

  @override
  Future<CourtSettings> get() async => settings;

  @override
  Future<void> update(CourtSettings settings) async => this.settings = settings;
}

class MockPlayerRepository implements PlayerRepository {
  List<Player> players = [];

  @override
  Future<List<Player>> getActive() async =>
      players.where((p) => p.isActive).toList();

  @override
  Future<List<Player>> getAll() async => players;

  @override
  Future<void> add(Player player) async => players.add(player);

  @override
  Future<void> addAll(List<Player> players) async {
    this.players.addAll(players);
  }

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
    final index = players.indexWhere((p) => p.id == player.id);
    if (index != -1) players[index] = player;
  }

  @override
  Future<void> updateAll(List<Player> players) async {
    for (final player in players) {
      await update(player);
    }
  }
}

class FixedMatchAlgorithm implements MatchAlgorithm {
  @override
  List<Game> generateMatches({
    required List<MatchType> matchTypes,
    required PlayerStatsPool playerPool,
  }) {
    final allPlayers = playerPool.all.map((ps) => ps.player).toList();

    if (allPlayers.length < 4) return [];

    return [
      Game(
        MatchType.maleDoubles,
        Team(allPlayers[0], allPlayers[1]),
        Team(allPlayers[2], allPlayers[3]),
      )
    ];
  }
}

void main() {
  late SessionNotifier notifier;
  late MockSessionHistoryRepository sessionRepo;
  late MockCourtSettingsRepository courtRepo;
  late MockPlayerRepository playerRepo;

  setUp(() {
    sessionRepo = MockSessionHistoryRepository();
    courtRepo = MockCourtSettingsRepository();
    playerRepo = MockPlayerRepository();
    final service = MatchMakingService(FixedMatchAlgorithm(), playerRepo);

    notifier = SessionNotifier(
      playerRepository: playerRepo,
      sessionRepository: sessionRepo,
      courtSettingsRepository: courtRepo,
      matchMakingService: service,
    );
  });

  test('a failed history write preserves the round and undo state', () async {
    final original = Session(1, []);
    await sessionRepo.add(original);
    final history = SessionNotifier(
      playerRepository: playerRepo,
      sessionRepository: sessionRepo,
      courtSettingsRepository: courtRepo,
      matchMakingService: MatchMakingService(FixedMatchAlgorithm(), playerRepo),
    );
    addTearDown(history.dispose);
    await history.getCurrentSettings();

    sessionRepo.failWrites = true;
    await expectLater(history.updateSession(Session(1, [])), throwsStateError);
    expect(history.sessions.single, same(original));
    expect(sessionRepo.sessions.single, same(original));
    expect(history.canUndo, isFalse);

    sessionRepo.failWrites = false;
    await history.updateSession(Session(1, []));
    sessionRepo.failWrites = true;
    await expectLater(history.revertToPreviousState(), throwsStateError);
    expect(history.sessions.single, same(sessionRepo.sessions.single));
    expect(history.canUndo, isTrue);

    sessionRepo.failWrites = false;
    await history.revertToPreviousState();
    expect(history.sessions.single.toJson(), original.toJson());
    expect(history.canUndo, isFalse);
  });

  for (final (accept, changePlayers) in [
    (true, false),
    (false, false),
    (null, false),
    (true, true),
  ]) {
    test('rotation confirmation (accept=$accept, stale=$changePlayers)',
        () async {
      final players = List.generate(
        8,
        (i) => Player(
          id: '$i',
          name: 'P$i',
          yomigana: '',
          gender: Gender.male,
        ),
      );
      final first = players.take(4).toList();
      final second = players.skip(4).toList();
      List<Game> games(List<Player> group) => [
            Game(MatchType.maleDoubles, Team(group[0], group[1]),
                Team(group[2], group[3])),
          ];
      playerRepo.players = players;
      sessionRepo.sessions.addAll([
        Session(1, games(first), restingPlayers: second),
        Session(2, games(second), restingPlayers: first),
      ]);
      final rotationNotifier = SessionNotifier(
        playerRepository: playerRepo,
        sessionRepository: sessionRepo,
        courtSettingsRepository: courtRepo,
        matchMakingService:
            MatchMakingService(FixedMatchAlgorithm(), playerRepo),
      );
      addTearDown(rotationNotifier.dispose);
      await rotationNotifier.onPlayersUpdated();

      final settings = CourtSettings([MatchType.maleDoubles]);
      String? restName;
      late List<Game> selectedPreview;
      final index = await rotationNotifier.generateSessionWithSettings(
        settings,
        confirmRotationException: (normal, alternative, rests) async {
          selectedPreview = accept == true ? alternative : normal;
          final preview = rotationNotifier.previewMatchHistory(selectedPreview);
          final firstPlayer = selectedPreview.first.teamA.player1.id;
          final recorded =
              rotationNotifier.playerStatsPool.getPlayer(firstPlayer);
          expect(preview.history.last.games, orderedEquals(selectedPreview));
          expect(preview.pool.getPlayer(firstPlayer).stats.totalMatches,
              recorded.stats.totalMatches + 1);
          expect(recorded.stats.totalMatches, 1);
          expect(sessionRepo.sessions, hasLength(2));
          expect(rests, hasLength(1));
          expect(rests.single.rounds, 2);
          restName = rests.single.name;
          expect(first.map((player) => player.name), contains(restName));
          if (changePlayers) {
            playerRepo.players = players.skip(1).toList();
            await rotationNotifier.onPlayersUpdated();
          }
          return accept;
        },
      );

      if (accept == null || changePlayers) {
        expect(index, isNull);
        expect(sessionRepo.sessions, hasLength(2));
        expect(rotationNotifier.isGenerating, isFalse);
        return;
      }
      expect(index, 3);
      expect(sessionRepo.sessions.last.games, orderedEquals(selectedPreview));
      final restAfter = sessionRepo.sessions.last.restingPlayers.toSet();
      expect(restAfter.intersection(first.toSet()), hasLength(accept ? 1 : 0));
      expect(restAfter.intersection(second.toSet()), hasLength(accept ? 3 : 4));
      if (accept) {
        final approved = restAfter.intersection(first.toSet()).single;
        expect(approved.name, restName);
        final saved = sessionRepo.sessions.last;
        expect(Session.fromJson(saved.toJson()).approvedRestIds, {approved.id});

        await rotationNotifier.recalculateSession(3, settings);
        expect(sessionRepo.sessions.last.restingPlayers.map((p) => p.id),
            contains(approved.id));
        expect(sessionRepo.sessions.last.approvedRestIds, {approved.id});

        playerRepo.players = [approved, ...second.take(3)];
        await rotationNotifier.onPlayersUpdated();
        final before = sessionRepo.sessions.last;
        await expectLater(rotationNotifier.recalculateSession(3, settings),
            throwsA(isA<ApprovedRestUnavailable>()));
        expect(sessionRepo.sessions.last, same(before));
        await rotationNotifier.recalculateSession(3, settings,
            keepApprovedRests: false);
        expect(sessionRepo.sessions.last.approvedRestIds, isEmpty);
      }

      if (!accept) {
        for (var i = 0; i < 2; i++) {
          await rotationNotifier.generateSessionWithSettings(
            settings,
            confirmRotationException: (_, __, ___) async =>
                throw StateError('同じ条件でダイアログを再表示しました。'),
          );
        }
      }
    });
  }

  for (final (accept, repeatedPairs) in [
    (false, true),
    (true, true),
  ]) {
    test(
        'saves the chosen childcare plan after confirmation '
        '(accept=$accept, repeatedPairs=$repeatedPairs)', () async {
      // 6人・1面、夫婦2組（選手0-選手1、選手2-選手3）。通常案（選手0・選手2が
      // 育児担当）で出る4人（選手1・3・4・5）は、どの組み方も2回ずつ組んでいる。
      // 入れ替え案で選手2が出ると、前に組んだペアが大きく減るので案が出る。
      // その履歴がなければ、通常案でも新しいペアを組めるので案は出ない。
      final players = List.generate(
        6,
        (i) => Player(
          id: 'p$i',
          name: '選手$i',
          yomigana: '',
          gender: i.isEven ? Gender.male : Gender.female,
          excludedPartnerId: i < 4 ? 'p${i ^ 1}' : null,
        ),
      );
      playerRepo.players = players;
      final pairings = [
        ((1, 3), (4, 5)),
        ((1, 4), (3, 5)),
        ((1, 5), (3, 4)),
      ];
      for (var i = 0; i < (repeatedPairs ? pairings.length * 2 : 0); i++) {
        final ((a, b), (c, d)) = pairings[i % pairings.length];
        sessionRepo.sessions.add(Session(
          i + 1,
          [
            Game(MatchType.fixedDoubles, Team(players[a], players[b]),
                Team(players[c], players[d]))
          ],
          restingPlayers: [players[0], players[2]],
        ));
      }
      final offset = sessionRepo.sessions.length;
      for (var i = 0; i < 4; i++) {
        final resting = i.isEven ? {0, 2} : {1, 3};
        final playing = [
          for (var j = 0; j < players.length; j++)
            if (!resting.contains(j)) players[j],
        ];
        sessionRepo.sessions.add(Session(
          offset + i + 1,
          [
            Game(MatchType.fixedDoubles, Team(playing[0], playing[1]),
                Team(playing[2], playing[3]))
          ],
          restingPlayers: [for (final j in resting) players[j]],
          childcarePlayerIds: i.isEven ? {'p0', 'p2'} : {'p1', 'p3'},
        ));
      }
      final evaluator = GameEvaluator();
      final childcareNotifier = SessionNotifier(
        playerRepository: playerRepo,
        sessionRepository: sessionRepo,
        courtSettingsRepository: courtRepo,
        matchMakingService: MatchMakingService(
          BalancedMatchAlgorithm(
            courtAssignmentAlgorithm:
                StochasticCourtAssignmentAlgorithm(gameEvaluator: evaluator),
          ),
          playerRepo,
        ),
      );
      addTearDown(childcareNotifier.dispose);
      await childcareNotifier.onPlayersUpdated();
      final recommendation =
          childcareNotifier.recommendAutoCourts(1, AutoCourtPolicy.balance)!;
      expect(recommendation.forcedRestIds, {'p0', 'p2'});
      var confirmations = 0;
      late List<Game> selectedPreview;
      final result = await childcareNotifier.generateSessionWithSettings(
        CourtSettings(recommendation.matchTypes,
            autoCourtCount: 1, isAutoRecommendMode: true),
        recommendation: recommendation,
        confirmChildcareException: (normal, alternative, rests) async {
          confirmations++;
          selectedPreview = accept ? alternative : normal;
          expect(sessionRepo.sessions, hasLength(offset + 4));
          expect(rests.single.rounds, 2);
          expect(rests.single.name, anyOf('選手1', '選手3'));
          return accept;
        },
      );

      expect(confirmations, repeatedPairs ? 1 : 0);
      if (!repeatedPairs) selectedPreview = sessionRepo.sessions.last.games;
      expect(result, offset + 5);
      final saved = sessionRepo.sessions.last;
      expect(saved.childcarePlayerIds.intersection({'p1', 'p3'}),
          hasLength(accept && repeatedPairs ? 1 : 0));
      expect(saved.restingPlayers.map((player) => player.id),
          containsAll(saved.childcarePlayerIds));
      expect(saved.games, orderedEquals(selectedPreview));
    });
  }

  for (final changePlayers in [false, true]) {
    test('generation uses a current recommendation (stale=$changePlayers)',
        () async {
      final players = List.generate(
        7,
        (i) => Player(
          id: '$i',
          name: 'P$i',
          yomigana: '',
          gender: i < 5 ? Gender.male : Gender.female,
        ),
      );
      playerRepo.players = players;
      final previousGame = Game(
        MatchType.maleDoubles,
        Team(players[0], players[1]),
        Team(players[2], players[3]),
      );
      sessionRepo.sessions.add(
        Session(1, [previousGame], restingPlayers: players.skip(4).toList()),
      );

      final evaluator = GameEvaluator();
      final autoNotifier = SessionNotifier(
        playerRepository: playerRepo,
        sessionRepository: sessionRepo,
        courtSettingsRepository: courtRepo,
        matchMakingService: MatchMakingService(
          BalancedMatchAlgorithm(
            courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
              gameEvaluator: evaluator,
            ),
          ),
          playerRepo,
        ),
      );
      addTearDown(autoNotifier.dispose);

      await autoNotifier.onPlayersUpdated();
      final recommendation = const AutoMatchTypeService().recommend(
        autoNotifier.playerStatsPool,
        1,
        AutoCourtPolicy.mix,
      )!;
      final selectedMan =
          recommendation.playerIds.firstWhere((id) => int.parse(id) < 5);
      if (changePlayers) {
        await playerRepo.update(
          players[int.parse(selectedMan)].copyWith(isMustRest: true),
        );
        await autoNotifier.onPlayersUpdated();
      }

      final index = await autoNotifier.generateSessionWithSettings(
        CourtSettings(recommendation.matchTypes, isAutoRecommendMode: true),
        recommendation: recommendation,
      );

      expect(index, 2);
      final game = sessionRepo.sessions.last.games.single;
      expect(game.type, MatchType.mixedDoubles);
      final actual = {
        game.teamA.player1.id,
        game.teamA.player2.id,
        game.teamB.player1.id,
        game.teamB.player2.id,
      };
      expect(actual, containsAll(['5', '6']));
      if (changePlayers) {
        expect(actual, isNot(contains(selectedMan)));
      } else {
        expect(actual, unorderedEquals(recommendation.playerIds));
      }
    });
  }

  test('does not save an FD round when a restriction leaves only three players',
      () async {
    playerRepo.players = List.generate(
      4,
      (i) => Player(
        id: '$i',
        name: 'P$i',
        yomigana: '',
        gender: Gender.male,
        excludedPartnerId: i < 2 ? '${1 - i}' : null,
      ),
    );
    await notifier.onPlayersUpdated();
    const settings = CourtSettings([MatchType.fixedDoubles]);

    expect(
        notifier.checkRequirements(settings.matchTypes).canGenerate, isFalse);
    await expectLater(
      notifier.generateSessionWithSettings(settings),
      throwsA(isA<StateError>()),
    );
    expect(sessionRepo.sessions, isEmpty);
  });

  group('SessionNotifier - 統計計算', () {
    test('試合履歴に基づいて正しく出場回数と詳細統計が計算されること', () async {
      const p1 =
          Player(id: '1', name: 'P1', yomigana: 'p1', gender: Gender.male);
      const p2 =
          Player(id: '2', name: 'P2', yomigana: 'p2', gender: Gender.male);
      const p3 =
          Player(id: '3', name: 'P3', yomigana: 'p3', gender: Gender.male);
      const p4 =
          Player(id: '4', name: 'P4', yomigana: 'p4', gender: Gender.male);
      playerRepo.players = [p1, p2, p3, p4];

      // プレイヤーが追加されたことを通知して notifier 内部のキャッシュプールを更新する
      await notifier.onPlayersUpdated();

      await notifier
          .generateSessionWithSettings(CourtSettings([MatchType.maleDoubles]));

      final stats1 = notifier.playerStatsPool.all
          .firstWhere((p) => p.player.id == '1')
          .stats;

      expect(stats1.totalMatches, 1);
      expect(stats1.partnerCounts['2'], 1);
      expect(stats1.opponentCounts['3'], 1);
      expect(stats1.opponentCounts['4'], 1);
    });

    test('指定セッション時点までの統計を取得できること', () async {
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

      playerRepo.players = [p1, p2, p3, p4, p5];
      sessionRepo.sessions = [
        Session(
          1,
          [Game(MatchType.maleDoubles, Team(p1, p3), Team(p2, p4))],
          restingPlayers: [p5],
        ),
        Session(
          2,
          [Game(MatchType.maleDoubles, Team(p1, p2), Team(p3, p4))],
          restingPlayers: [p5],
        ),
      ];

      final service = MatchMakingService(FixedMatchAlgorithm(), playerRepo);
      final scopedNotifier = SessionNotifier(
        playerRepository: playerRepo,
        sessionRepository: sessionRepo,
        courtSettingsRepository: courtRepo,
        matchMakingService: service,
      );
      await Future<void>.delayed(Duration.zero);
      await scopedNotifier.onPlayersUpdated();

      final upTo1 = scopedNotifier.getPlayerStatsPoolUpToSession(1);
      final upTo2 = scopedNotifier.getPlayerStatsPoolUpToSession(2);

      final p1StatsUpTo1 =
          upTo1.all.firstWhere((p) => p.player.id == '1').stats;
      final p1StatsUpTo2 =
          upTo2.all.firstWhere((p) => p.player.id == '1').stats;
      final p5StatsUpTo1 =
          upTo1.all.firstWhere((p) => p.player.id == '5').stats;

      expect(p1StatsUpTo1.partnerCounts['2'], isNull);
      expect(p1StatsUpTo2.partnerCounts['2'], 1);
      expect(p5StatsUpTo1.restedLastTime, isTrue);
      expect(p5StatsUpTo1.sessionsSinceLastRest, 0);
    });
  });

  group('SessionNotifier - メンバー入れ替え', () {
    test('入れ替え後に詳細統計も再計算されること', () async {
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
      playerRepo.players = [p1, p2, p3, p4, p5];

      await notifier.onPlayersUpdated();

      await notifier
          .generateSessionWithSettings(CourtSettings([MatchType.maleDoubles]));

      final session = notifier.sessions.first;
      // P1 と P5 を入れ替える
      final newGames = [
        Game(MatchType.maleDoubles, Team(p5, p2), Team(p3, p4))
      ];
      await notifier.updateSession(
          session.copyWith(games: newGames, restingPlayers: [p1]));

      final pool = notifier.playerStatsPool;
      expect(
          pool.all.firstWhere((p) => p.player.id == '1').stats.totalMatches, 0);
      expect(
          pool.all.firstWhere((p) => p.player.id == '5').stats.totalMatches, 1);
    });
    test('性別が異なる選手の交代で保存種目と出場履歴を更新し、取り消せる', () async {
      final men = List.generate(
        4,
        (i) => Player(
          id: 'm$i',
          name: 'M$i',
          yomigana: 'm$i',
          gender: Gender.male,
        ),
      );
      final women = List.generate(
        6,
        (i) => Player(
          id: 'w$i',
          name: 'W$i',
          yomigana: 'w$i',
          gender: Gender.female,
        ),
      );
      playerRepo.players = [...men, ...women];
      final originalGame = Game(
        MatchType.maleDoubles,
        Team(men[0], men[1]),
        Team(men[2], men[3]),
      );
      final untouchedCourt = Game(
        MatchType.fixedDoubles,
        Team(women[2], women[3]),
        Team(women[4], women[5]),
      );
      final session = Session(
          1,
          [
            originalGame,
            untouchedCourt,
          ],
          restingPlayers: women.take(2).toList());
      await sessionRepo.add(session);
      final historyNotifier = SessionNotifier(
        playerRepository: playerRepo,
        sessionRepository: sessionRepo,
        courtSettingsRepository: courtRepo,
        matchMakingService: MatchMakingService(
          FixedMatchAlgorithm(),
          playerRepo,
        ),
      );
      addTearDown(historyNotifier.dispose);
      await Future<void>.delayed(Duration.zero);
      historyNotifier.getPlayerStatsPoolUpToSession(1);

      final firstChanges = await historyNotifier.swapPlayers(
        historyNotifier.sessions.single,
        men[0],
        women[0],
      );
      expect(
        sessionRepo.sessions.single.games.first.type,
        MatchType.fixedDoubles,
      );
      expect(firstChanges.map((c) => (c.courtNumber, c.from, c.to)),
          [(1, MatchType.maleDoubles, MatchType.fixedDoubles)]);

      final secondChanges = await historyNotifier.swapPlayers(
        historyNotifier.sessions.single,
        men[2],
        women[1],
      );
      expect(secondChanges.single.message, '第1コートが混合ダブルスに変わりました');
      final saved = Session.fromJson(sessionRepo.sessions.single.toJson());
      expect(saved.games.map((game) => game.type), [
        MatchType.mixedDoubles,
        MatchType.fixedDoubles,
      ]);
      expect(saved.restingPlayers.map((p) => p.id), ['m0', 'm2']);
      for (final player in [men[1], men[3], women[0], women[1]]) {
        final stats = historyNotifier
            .getPlayerStatsPoolUpToSession(1)
            .getPlayer(player.id)
            .stats;
        expect(stats.typeCounts, {MatchType.mixedDoubles: 1});
        expect(stats.lastMatchType, MatchType.mixedDoubles);
      }
      expect(
        historyNotifier.playerStatsPool.getPlayer('m0').stats.typeCounts,
        isEmpty,
      );

      await historyNotifier.revertToPreviousState();
      expect(
        sessionRepo.sessions.single.games.first.type,
        MatchType.fixedDoubles,
      );
      expect(historyNotifier.playerStatsPool.getPlayer('m2').stats.typeCounts, {
        MatchType.fixedDoubles: 1,
      });
      // 男女の構成が変わらない入れ替えでは通知しない。
      expect(
        await historyNotifier.swapPlayers(
          historyNotifier.sessions.single,
          men[1],
          men[3],
        ),
        isEmpty,
      );
    });

    test('コート内の交代で男女別ペアになった試合はFDにする', () {
      const m1 = Player(
        id: 'm1',
        name: 'M1',
        yomigana: 'm1',
        gender: Gender.male,
      );
      const m2 = Player(
        id: 'm2',
        name: 'M2',
        yomigana: 'm2',
        gender: Gender.male,
      );
      const w1 = Player(
        id: 'w1',
        name: 'W1',
        yomigana: 'w1',
        gender: Gender.female,
      );
      const w2 = Player(
        id: 'w2',
        name: 'W2',
        yomigana: 'w2',
        gender: Gender.female,
      );
      final mixed = Game(
        MatchType.mixedDoubles,
        const Team(m1, w1),
        const Team(m2, w2),
      );
      final free = mixed.swapPlayers(w1, m2);

      expect(free.type, MatchType.fixedDoubles);
      expect(free.swapPlayers(m1, m2).type, MatchType.fixedDoubles);
      expect(free.swapPlayers(w1, m2).type, MatchType.mixedDoubles);
    });

    group('SessionNotifier - 同時出場制限を考慮したバリデーション', () {
      test('同時出場制限で人数不足になる構成は生成不可になること', () async {
        const m1 = Player(
          id: 'm1',
          name: 'M1',
          yomigana: 'm1',
          gender: Gender.male,
          excludedPartnerId: 'f1',
        );
        const m2 =
            Player(id: 'm2', name: 'M2', yomigana: 'm2', gender: Gender.male);
        const f1 = Player(
          id: 'f1',
          name: 'F1',
          yomigana: 'f1',
          gender: Gender.female,
          excludedPartnerId: 'm1',
        );
        const f2 =
            Player(id: 'f2', name: 'F2', yomigana: 'f2', gender: Gender.female);
        const f3 =
            Player(id: 'f3', name: 'F3', yomigana: 'f3', gender: Gender.female);
        const f4 =
            Player(id: 'f4', name: 'F4', yomigana: 'f4', gender: Gender.female);

        playerRepo.players = [m1, m2, f1, f2, f3, f4];
        await notifier.onPlayersUpdated();

        final mixedOnly = notifier.checkRequirements([MatchType.mixedDoubles]);
        final femaleOnly =
            notifier.checkRequirements([MatchType.femaleDoubles]);

        expect(mixedOnly.canGenerate, isFalse);
        expect(mixedOnly.errorMessage, contains('同時出場制限'));
        expect(mixedOnly.predictedRestPlayerNames, isNotEmpty);
        expect(femaleOnly.canGenerate, isTrue);
      });

      test('同時出場制限で外れてもアクティブ人数が足りれば生成可能であること', () async {
        const m1 = Player(
          id: 'm1',
          name: 'M1',
          yomigana: 'm1',
          gender: Gender.male,
          excludedPartnerId: 'f1',
        );
        const m2 =
            Player(id: 'm2', name: 'M2', yomigana: 'm2', gender: Gender.male);
        const m3 =
            Player(id: 'm3', name: 'M3', yomigana: 'm3', gender: Gender.male);
        const f1 = Player(
          id: 'f1',
          name: 'F1',
          yomigana: 'f1',
          gender: Gender.female,
          excludedPartnerId: 'm1',
        );
        const f2 =
            Player(id: 'f2', name: 'F2', yomigana: 'f2', gender: Gender.female);
        const f3 =
            Player(id: 'f3', name: 'F3', yomigana: 'f3', gender: Gender.female);

        playerRepo.players = [m1, m2, m3, f1, f2, f3];
        await notifier.onPlayersUpdated();

        final mixedOnly = notifier.checkRequirements([MatchType.mixedDoubles]);

        expect(mixedOnly.canGenerate, isTrue);
        expect(mixedOnly.predictedRestPlayerNames, isNotEmpty);
      });

      test('非アクティブな人数をカウントしないこと', () async {
        const m1 =
            Player(id: 'm1', name: 'M1', yomigana: 'm1', gender: Gender.male);
        const m2 =
            Player(id: 'm2', name: 'M2', yomigana: 'm2', gender: Gender.male);
        const m3 =
            Player(id: 'm3', name: 'M3', yomigana: 'm3', gender: Gender.male);
        const m4 = Player(
          id: 'm4',
          name: 'M4',
          yomigana: 'm4',
          gender: Gender.male,
          isActive: false,
        );

        playerRepo.players = [m1, m2, m3, m4];
        await notifier.onPlayersUpdated();

        final maleOnly = notifier.checkRequirements([MatchType.maleDoubles]);

        expect(maleOnly.canGenerate, isFalse);
        expect(maleOnly.errorMessage, contains('男性が不足します'));
      });

      test('FD (Fixed Doubles) を含む構成のバリデーションができること', () async {
        const m1 =
            Player(id: 'm1', name: 'M1', yomigana: 'm1', gender: Gender.male);
        const m2 =
            Player(id: 'm2', name: 'M2', yomigana: 'm2', gender: Gender.male);
        const f1 =
            Player(id: 'f1', name: 'F1', yomigana: 'f1', gender: Gender.female);
        const f2 =
            Player(id: 'f2', name: 'F2', yomigana: 'f2', gender: Gender.female);

        playerRepo.players = [m1, m2, f1, f2];
        await notifier.onPlayersUpdated();

        // 合計4人いれば FD は生成可能
        final fdOnly = notifier.checkRequirements([MatchType.fixedDoubles]);
        expect(fdOnly.canGenerate, isTrue);

        // 5人必要な構成（MD + FD など）は生成不可
        final tooMany = notifier
            .checkRequirements([MatchType.maleDoubles, MatchType.fixedDoubles]);
        expect(tooMany.canGenerate, isFalse);
      });
    });
  });
}
