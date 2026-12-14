import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/match_alternative.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';
import 'package:game_member_generator/domain/services/rotation_history.dart';

void main() {
  final players = List.generate(8,
      (i) => Player(id: '$i', name: 'P$i', yomigana: '', gender: Gender.male));
  const md = MatchType.maleDoubles;
  Game game(int a, int b, int c, int d) =>
      Game(md, Team(players[a], players[b]), Team(players[c], players[d]));
  final first = game(0, 1, 2, 3);
  final second = game(4, 5, 6, 7);
  final stats =
      PlayerStatsCalculator().buildPool(allPlayers: players, sessions: [
    Session(1, [first], restingPlayers: players.skip(4).toList()),
    Session(2, [second], restingPlayers: players.take(4).toList()),
  ]);
  test('休み指定で除外した直前回を飛ばしても2回前の重みを保つ', () {
    final history = RotationHistory(
        pool: stats,
        available: stats.all,
        forcedRestIds: {'7'},
        slots: 4,
        window: 3,
        byGender: true);
    final partial = {'0', '1', '2', '4'};
    expect(history.repetitions(partial), 0);
    expect(history.overlap(partial), 6);
    expect(history.repetitions({'0', '1', '2', '3'}), 1);
    expect(history.overlap({'4', '5', '6', '7'}), 0);
  });

  test('一方の性別だけが同じ場合も自動設定で検知する', () {
    final roster = [
      ...players.take(4),
      for (final p in players.skip(4)) p.copyWith(gender: Gender.female)
    ];
    final pool = PlayerStatsPool(
        PlayerStatsCalculator().buildPool(allPlayers: roster, sessions: []).all,
        previousMaleSelections: [
          {'0', '1'}
        ],
        previousFemaleSelections: [
          {'4', '5'}
        ]);
    RotationHistory history(bool byGender) => RotationHistory(
        pool: pool,
        available: pool.all,
        forcedRestIds: {},
        slots: 4,
        window: 3,
        byGender: byGender);
    final ids = {'0', '1', '6', '7'};
    expect(history(true).repetitions(ids), 1);
    expect(history(false).repetitions(ids), 0);
  });

  test('最終案のコートから追加の連続休みを求め、追加がなければ確認しない', () {
    MatchGenerationResult result(Game g) => MatchGenerationResult(
        games: [g],
        restingPlayers: players
            .where((p) =>
                !g.teamA.containsPlayer(p.id) && !g.teamB.containsPlayer(p.id))
            .toList());
    MatchAlternative? propose(Game g) => buildRotationAlternative(
            normal: (
              settings: const CourtSettings([md]),
              result: result(first),
              childcareIds: <String>{}
            ),
            generated: result(g),
            playersWithRestStreak:
                stats.all.where((p) => p.stats.consecutiveRests > 0));
    expect(propose(first), isNull);
    expect(propose(game(0, 1, 2, 4))!.additionalRests,
        [(playerId: '3', name: 'P3', rounds: 2)]);
  });
}
