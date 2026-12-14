import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/group_history.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/match_alternative.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';

void main() {
  final players = List.generate(
    5,
    (i) => Player(id: '$i', name: 'P$i', yomigana: '', gender: Gender.male),
  );
  const type = MatchType.maleDoubles;
  Game game(int last) => Game(
        type,
        Team(players[0], players[1]),
        Team(players[2], players[last]),
      );

  MatchAlternative? propose(
      {Map<String, int> quartetWeights = const {},
      int excess = 0,
      int appearances = 0}) {
    final pool = PlayerStatsPool([
      for (final player in players)
        PlayerWithStats(
          player: player,
          stats: PlayerStats(
            totalMatches: player.id == '3' ? 1 + appearances : 1,
            totalRests: 0,
            consecutiveRests: player.id == '3' ? 1 : 0,
            typeCounts: const {},
            partnerCounts: const {},
            opponentCounts: {
              if (player.id == '3') '2': excess,
              if (player.id == '2') '3': excess,
            },
            quartetWeights: quartetWeights,
          ),
        ),
    ]);
    return buildRotationAlternative(
      normal: (
        settings: const CourtSettings([type]),
        result: MatchGenerationResult(
          games: [game(3)],
          restingPlayers: [players[3]],
        ),
        childcareIds: <String>{},
      ),
      generated: MatchGenerationResult(games: [game(4)], restingPlayers: []),
      pool: pool,
    );
  }

  test('a roster swap with no measurable benefit does not justify another rest',
      () {
    expect(propose(), isNull);
  });

  test('court quartet history justifies a swap based on the final games', () {
    final key = GroupHistory.key(['0', '1', '2', '3']);
    final alternative = propose(quartetWeights: {key: 3});
    expect(alternative?.additionalRests, [
      (playerId: '3', name: 'P3', rounds: 2),
    ]);
  });

  test('出場回数差だけの改善では追加の連続休みを提案しない', () {
    expect(propose(appearances: 2), isNull);
  });

  test('対戦が集中していた相手との同席を避ける案は提示する', () {
    expect(propose(excess: 4), isNotNull);
  });
}
