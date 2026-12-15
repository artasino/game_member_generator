import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

void main() {
  group('PlayerStatsCalculator', () {
    const p1 =
        Player(id: 'p1', name: 'P1', yomigana: 'p1', gender: Gender.male);
    const p2 =
        Player(id: 'p2', name: 'P2', yomigana: 'p2', gender: Gender.male);
    const p3 =
        Player(id: 'p3', name: 'P3', yomigana: 'p3', gender: Gender.male);
    const p4 =
        Player(id: 'p4', name: 'P4', yomigana: 'p4', gender: Gender.male);
    const p5 =
        Player(id: 'p5', name: 'P5', yomigana: 'p5', gender: Gender.male);

    final players = [p1, p2, p3, p4, p5];

    final sessions = [
      Session(
        1,
        [Game(MatchType.maleDoubles, Team(p1, p2), Team(p3, p4))],
        restingPlayers: [p5],
      ),
      Session(
        2,
        [Game(MatchType.maleDoubles, Team(p2, p3), Team(p4, p5))],
        restingPlayers: [p1],
      ),
      Session(
        3,
        [Game(MatchType.maleDoubles, Team(p2, p4), Team(p3, p5))],
        restingPlayers: [p1],
      ),
    ];

    test('同時出場は別コートも数え、休憩は除く', () {
      final others = [
        for (var i = 6; i <= 8; i++) p5.copyWith(id: 'p$i'),
      ];
      final history = [
        ...sessions,
        for (var round = 4; round <= 7; round++)
          Session(round, [
            Game(MatchType.maleDoubles, Team(p1, p2), Team(p3, p4)),
            Game(MatchType.maleDoubles, Team(p5, others[0]),
                Team(others[1], others[2])),
          ]),
      ];
      final pool = PlayerStatsCalculator()
          .buildPool(allPlayers: [...players, ...others], sessions: history);
      final a = pool.getPlayer('p1');
      final teammate = pool.getPlayer('p2');
      final otherCourt = pool.getPlayer('p5');
      expect(a.stats.coAppearanceCounts['p5'], 4);
      expect(otherCourt.stats.coAppearanceCounts['p1'], 4);
      expect(a.stats.courtCount('p5'), 0);
      expect(a.stats.coAppearanceCounts['p2'], 5);
      expect(GameEvaluator.courtOpportunityBonus([a, otherCourt]),
          greaterThan(GameEvaluator.courtOpportunityBonus([a, teammate])));
      expect(GameEvaluator.courtOpportunityBonus([a, teammate]), 0);
      expect(
          GameEvaluator.courtOpportunityBonus([a, otherCourt],
              genders: {Gender.female}),
          0);
    });

    test('counts alternating ordinary rests as missed joint appearances', () {
      final p6 = p5.copyWith(id: 'p6', lateArrivalRound: 2);
      final history = [
        sessions.first.copyWith(restingPlayers: [p5, p6]),
        ...sessions.skip(1),
        Session(4, sessions.first.games,
            restingPlayers: [p5.copyWith(isEarlyDeparture: true), p6]),
        Session(5, sessions.first.games,
            restingPlayers: [p5.copyWith(isMustRest: true), p6]),
        Session(6, sessions.first.games,
            restingPlayers: [p5, p6], childcarePlayerIds: {'p5'}),
        Session(7, sessions.first.games,
            restingPlayers: [p5, p6], approvedRestIds: {'p5'}),
        Session(8, sessions.first.games,
            restingPlayers: [p5.copyWith(isActive: false), p6]),
        Session(9, sessions.first.games, restingPlayers: [p4]),
      ];
      final pool = PlayerStatsCalculator().buildPool(
        allPlayers: [...players, p6],
        sessions: history,
      );
      final a = pool.getPlayer('p1').stats;
      final b = pool.getPlayer('p5').stats;
      expect(a.missedJointAppearances['p5'], 3);
      expect(b.missedJointAppearances['p1'], 3);
      expect(a.missedJointAppearances['p6'], 5);
      expect(a.missedJointAppearances['p4'], 2);
      expect(pool.getPlayer('p6').stats.sameGenderCoverageDeficit,
          greaterThan(a.sameGenderCoverageDeficit));
      expect(pool.getPlayer('p2').stats.sameGenderCoverageDeficit, 0);
    });

    test(
        '休憩関連の統計値（restedLastTime / sessionsSinceLastRest / consecutiveRests）を計算できる',
        () {
      final calculator = PlayerStatsCalculator();
      final pool =
          calculator.buildPool(allPlayers: players, sessions: sessions);

      final p1Stats = pool.getPlayer('p1').stats;
      final p2Stats = pool.getPlayer('p2').stats;

      expect(p1Stats.restedLastTime, isTrue);
      expect(p1Stats.sessionsSinceLastRest, 0);
      expect(p1Stats.consecutiveRests, 2);

      expect(p2Stats.restedLastTime, isFalse);
      expect(p2Stats.sessionsSinceLastRest, 3);
      expect(p2Stats.consecutiveRests, 0);
    });

    test('試合種別・ペア・対戦相手の集計と lastMatchType を計算できる', () {
      final calculator = PlayerStatsCalculator();
      final pool =
          calculator.buildPool(allPlayers: players, sessions: sessions);

      final p2Stats = pool.getPlayer('p2').stats;

      expect(p2Stats.totalMatches, 3);
      expect(p2Stats.totalRests, 0);
      expect(p2Stats.typeCounts[MatchType.maleDoubles], 3);

      // p2 のペア: s1でp1, s2でp3, s3でp4
      expect(p2Stats.partnerCounts['p1'], 1);
      expect(p2Stats.partnerCounts['p3'], 1);
      expect(p2Stats.partnerCounts['p4'], 1);

      // p2 は p3 と s1/s3 で2回対戦
      expect(p2Stats.opponentCounts['p3'], 2);
      expect(p2Stats.lastMatchType, MatchType.maleDoubles);
    });

    test('FixedDoubles (FD) 形式の試合も出場回数、ペア・対戦履歴を記録する', () {
      final calculator = PlayerStatsCalculator();
      final fdSessions = [
        Session(
          1,
          [Game(MatchType.fixedDoubles, Team(p1, p2), Team(p3, p4))],
          restingPlayers: [p5],
        ),
      ];

      final pool =
          calculator.buildPool(allPlayers: players, sessions: fdSessions);
      final p1Stats = pool.getPlayer('p1').stats;

      // 出場回数とタイプ別カウントは記録される
      expect(p1Stats.totalMatches, 1);
      expect(p1Stats.typeCounts[MatchType.fixedDoubles], 1);

      // ペア履歴や対戦履歴も記録される
      expect(p1Stats.partnerCounts['p2'], 1);
      expect(p1Stats.opponentCounts['p3'], 1);
      expect(p1Stats.opponentCounts['p4'], 1);
    });
  });
}
