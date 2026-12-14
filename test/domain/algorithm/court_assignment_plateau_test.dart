import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/algorithm/session_score.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';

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

void main() {
  for (final barrier in [false, true]) {
    test(barrier ? '再始動で1交換では越えられない局所解を脱出する' : '同点を経由して配置を改善する', () {
      final originalBudget = AppConfig.loopCount;
      AppConfig.loopCount = barrier ? 1000 : 128;
      addTearDown(() => AppConfig.loopCount = originalBudget);
      final players = [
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
