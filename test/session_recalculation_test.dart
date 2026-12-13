// 「この試合を作り直す」で、育児担当の交代と出場回数の公平さが崩れないこと。
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';
import 'package:game_member_generator/presentation/notifiers/session_notifier.dart';

import 'session_notifier_test.dart';

void main() {
  late SessionNotifier notifier;

  setUp(() async {
    final playerRepo = MockPlayerRepository();
    // 男11・女10、夫婦2組（m0-f0, m1-f1）。
    playerRepo.players = [
      for (var i = 0; i < 11; i++)
        Player(
          id: 'm$i',
          name: '男$i',
          yomigana: '',
          gender: Gender.male,
          excludedPartnerId: i < 2 ? 'f$i' : null,
        ),
      for (var i = 0; i < 10; i++)
        Player(
          id: 'f$i',
          name: '女$i',
          yomigana: '',
          gender: Gender.female,
          excludedPartnerId: i < 2 ? 'm$i' : null,
        ),
    ];
    notifier = SessionNotifier(
      playerRepository: playerRepo,
      sessionRepository: MockSessionHistoryRepository(),
      courtSettingsRepository: MockCourtSettingsRepository(),
      matchMakingService: MatchMakingService(
        BalancedMatchAlgorithm(
          courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
            gameEvaluator: GameEvaluator(),
          ),
        ),
        playerRepo,
      ),
    );
    await notifier.onPlayersUpdated();
  });

  tearDown(() => notifier.dispose());

  const auto = CourtSettings(
    [MatchType.mixedDoubles, MatchType.mixedDoubles, MatchType.mixedDoubles],
    autoCourtCount: 3,
    isAutoRecommendMode: true,
  );

  Set<String> playingIds(Session session) => {
        for (final game in session.games)
          for (final player in [
            game.teamA.player1,
            game.teamA.player2,
            game.teamB.player1,
            game.teamB.player2,
          ])
            player.id,
      };

  CourtSettings sameTypes(Session session) => CourtSettings(
        session.games.map((game) => game.type).toList(),
        autoCourtCount: 3,
      );

  test('作り直しても育児担当を記録に残し、次の試合で交代する', () async {
    await notifier.generateSessionWithSettings(auto);
    final first = notifier.sessions.last;
    expect(first.childcarePlayerIds, hasLength(2));

    await notifier.recalculateSession(
      first.index,
      sameTypes(first),
      specifiedRestIds: first.childcarePlayerIds,
    );
    final recalculated = notifier.sessions.last;
    expect(recalculated.childcarePlayerIds, first.childcarePlayerIds);
    expect(
      playingIds(recalculated).intersection(first.childcarePlayerIds),
      isEmpty,
    );

    await notifier.generateSessionWithSettings(auto);
    final second = notifier.sessions.last;
    expect(
      second.childcarePlayerIds.intersection(first.childcarePlayerIds),
      isEmpty,
    );
  });

  test('休む側を指定せずに作り直しても、次の試合で同じ人を続けて休ませない', () async {
    for (var round = 0; round < 6; round++) {
      await notifier.generateSessionWithSettings(auto);
      final session = notifier.sessions.last;
      await notifier.recalculateSession(session.index, sameTypes(session));
      if (round == 0) continue;
      final previous = notifier.sessions[notifier.sessions.length - 2];
      final rested = {for (final p in previous.restingPlayers) p.id};
      final resting = {
        for (final p in notifier.sessions.last.restingPlayers) p.id,
      };
      expect(resting.intersection(rested), isEmpty, reason: '${round + 1}試合目');
    }
  });

  test('前の試合を作り直すときは、後の試合の出場回数を数えない', () async {
    await notifier.generateSessionWithSettings(auto);
    await notifier.generateSessionWithSettings(auto);

    final pool = notifier.getPlayerStatsPoolForRecalculation(1);
    expect(
      pool.all.map((player) => player.stats.totalMatches).toSet(),
      {0},
    );
  });
}
