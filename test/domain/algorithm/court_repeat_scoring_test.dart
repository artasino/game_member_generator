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
  final players = [
    for (final id in ['a', 'b', 'c', 'd', 'e'])
      Player(id: id, name: id, yomigana: '', gender: Gender.male),
  ];
  final [a, b, c, d, e] = players;
  final evaluator = GameEvaluator();
  final calculator = PlayerStatsCalculator();

  test('recent partners cost more than two older repetitions', () {
    final oldPairing = Game(MatchType.maleDoubles, Team(a, c), Team(b, d));
    final frequentPairing = Game(MatchType.maleDoubles, Team(a, d), Team(b, c));
    final recentPairing = Game(MatchType.maleDoubles, Team(a, b), Team(c, d));
    final pool = calculator.buildPool(
      allPlayers: players,
      sessions: [
        Session(1, [oldPairing]),
        Session(2, [oldPairing]),
        for (var i = 3; i <= 6; i++) Session(i, [frequentPairing]),
        Session(7, []),
        Session(8, []),
        Session(9, [recentPairing]),
      ],
    );
    final stats = pool.getPlayer(a.id).stats;
    expect(stats.partnerCounts, {'c': 2, 'd': 4, 'b': 1});
    expect(stats.recentPartnerCounts, {'b': 1});
    expect(stats.recentOpponentCounts, {'c': 1, 'd': 1});

    final best = evaluator.getBestGameForFour(
      MatchType.maleDoubles,
      [a, b, c, d].map((player) => pool.getPlayer(player.id)).toList(),
    );
    expect(best.game.teamA.player2.id, 'c');
  });

  test('the same four count as a repeat even with a different pairing', () {
    final recent = Game(MatchType.fixedDoubles, Team(a, b), Team(c, d));
    final other = Game(MatchType.fixedDoubles, Team(a, c), Team(b, e));
    final pool = calculator.buildPool(
      allPlayers: players,
      sessions: [
        Session(1, [other]),
        Session(2, []),
        Session(3, []),
        Session(4, [recent]),
        Session(5, [Game(MatchType.fixedDoubles, Team(d, a), Team(b, c))]),
      ],
    );
    final stats = pool.getPlayer(a.id).stats;
    final key = Game.rosterKey(['d', 'a', 'b', 'c']);
    expect(stats.courtRosterCounts[key], 2);
    expect(stats.recentCourtRosterCounts[key], 2);

    double score(List<Player> court) => evaluator
        .getBestGameForFour(
          MatchType.fixedDoubles,
          court.map((player) => pool.getPlayer(player.id)).toList(),
        )
        .score;
    expect(score([b, c, a, d]) - score([c, a, e, b]), 250);
  });
}
