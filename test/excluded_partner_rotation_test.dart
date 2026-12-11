// 同時出場制限のペアについて、数ラウンド分の組み合わせを実際に作って確かめる。
// - 2人が同じラウンドに出場しない（同性ペアも含む）
// - 2人が同時に休まない（同時に休むと次のラウンドでどちらかが連続休みになる）
// - どちらも連続で休まない
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';
import 'package:game_member_generator/presentation/notifiers/session_notifier.dart';

import 'session_notifier_test.dart' as base;

void main() {
  for (final (count, courts, mixedGender) in [
    (10, 2, false),
    (13, 2, false),
    (13, 2, true),
    (14, 2, true),
  ]) {
    final label = mixedGender ? '男女ペア' : '同性ペア';
    test('$count人 $courtsコート $label: 同時出場も同時休みも連続休みも起きない', () async {
      final a = 'p0';
      final b = mixedGender ? 'p1' : 'p2';
      for (var trial = 0; trial < 3; trial++) {
        final playerRepo = base.MockPlayerRepository();
        playerRepo.players = List.generate(
          count,
          (i) => Player(
            id: 'p$i',
            name: 'P$i',
            yomigana: '',
            gender: mixedGender && i.isOdd ? Gender.female : Gender.male,
            excludedPartnerId: switch ('p$i') {
              final id when id == a => b,
              final id when id == b => a,
              _ => null,
            },
          ),
        );
        final notifier = SessionNotifier(
          playerRepository: playerRepo,
          sessionRepository: base.MockSessionHistoryRepository(),
          courtSettingsRepository: base.MockCourtSettingsRepository(),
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
        final types = List.filled(
          courts,
          mixedGender ? MatchType.mixedDoubles : MatchType.maleDoubles,
        );
        Set<String>? previousRest;
        for (var round = 0; round < 10; round++) {
          await notifier.generateSessionWithSettings(CourtSettings(types));
          final rest =
              notifier.sessions.last.restingPlayers.map((p) => p.id).toSet();
          final where = 'trial $trial round $round rest=$rest';
          expect(rest.contains(a) || rest.contains(b), isTrue, reason: where);
          expect(rest.containsAll([a, b]), isFalse, reason: where);
          if (previousRest != null) {
            for (final id in [a, b]) {
              expect(
                previousRest.contains(id) && rest.contains(id),
                isFalse,
                reason: '$id rested twice: $where',
              );
            }
          }
          previousRest = rest;
        }
        notifier.dispose();
      }
    });
  }
}
