// 同時出場制限のペアについて、数ラウンド分の組み合わせを実際に作って確かめる。
// - 2人が同じラウンドに出場しない（同性ペアも含む）
// - 2人に限らず、誰も連続で休まない（2人がそろって休むと次のラウンドで
//   どちらかが連続休みになる人数なので、休む人は次のラウンドまで見て選ぶ）
import 'dart:math';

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

const _extended = bool.fromEnvironment('EXTENDED');

void main() {
  for (final (count, courts, mixedGender) in [
    (10, 2, false),
    (13, 2, false),
    (13, 2, true),
    (14, 2, true),
  ]) {
    final label = mixedGender ? '男女ペア' : '同性ペア';
    test('$count人 $courtsコート $label: 同時出場も連続休みも起きない', () async {
      final a = 'p0';
      final b = mixedGender ? 'p1' : 'p2';
      for (var trial = 0; trial < (_extended ? 3 : 1); trial++) {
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
                seed: trial,
                iterationBudget: 2000,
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
          if (previousRest != null) {
            expect(
              rest.intersection(previousRest),
              isEmpty,
              reason: 'rested twice: $where',
            );
          }
          previousRest = rest;
        }
        notifier.dispose();
      }
    });
  }

  test('男9・女10・3面の自動設定「男女別」で、夫婦2組がいても誰も連続で休まない', () async {
    // 自動設定では試合ごとに種目（男女の人数）が変わる。
    // 同じ種目のまま次の試合を作る前提だけで見積もると、片方が育児で休む親の
    // 相手も休ませてしまい、次の試合でどちらかがまた休むことがあった。
    const men = ['相原', '牛尾', '櫻井', '篠原', '鈴木よな', '太郎', '西崎', '針生', 'ひろき'];
    const women = [
      '大西', '鈴木', 'ちあき', '辻', 'なお', //
      'なな', '松浦', 'やまかな', 'ゆきほ', 'ゆな',
    ];
    const partners = {
      '鈴木よな': '鈴木',
      '鈴木': '鈴木よな',
      '太郎': 'やまかな',
      'やまかな': '太郎',
    };
    // 実際のアプリと同じく、IDは名前と関係のないランダムな文字列にする。
    // どちらの親が先に育児担当になるかがIDの並びで変わる。
    for (var trial = 0; trial < (_extended ? 12 : 1); trial++) {
      final random = Random(trial);
      final ids = {
        for (final name in [...men, ...women])
          name: List.generate(8, (_) => random.nextInt(16).toRadixString(16))
              .join(),
      };
      final playerRepo = base.MockPlayerRepository();
      Player member(String name, Gender gender) => Player(
            id: ids[name]!,
            name: name,
            yomigana: '',
            gender: gender,
            excludedPartnerId: ids[partners[name]],
          );
      playerRepo.players = [
        for (final name in men) member(name, Gender.male),
        for (final name in women) member(name, Gender.female),
      ];
      final notifier = SessionNotifier(
        playerRepository: playerRepo,
        sessionRepository: base.MockSessionHistoryRepository(),
        courtSettingsRepository: base.MockCourtSettingsRepository(),
        matchMakingService: MatchMakingService(
          BalancedMatchAlgorithm(
            courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
              gameEvaluator: GameEvaluator(),
              seed: trial,
              iterationBudget: 2000,
            ),
          ),
          playerRepo,
        ),
      );
      await notifier.onPlayersUpdated();
      const settings = CourtSettings(
        [
          MatchType.mixedDoubles,
          MatchType.mixedDoubles,
          MatchType.mixedDoubles
        ],
        autoCourtPolicy: AutoCourtPolicy.genderSeparated,
        isAutoRecommendMode: true,
      );
      Set<String>? previousRest;
      for (var round = 0; round < 4; round++) {
        await notifier.generateSessionWithSettings(settings);
        final rest = {
          for (final player in notifier.sessions.last.restingPlayers)
            player.name,
        };
        if (previousRest != null) {
          expect(
            rest.intersection(previousRest),
            isEmpty,
            reason: 'trial $trial round $round rest=$rest',
          );
        }
        previousRest = rest;
      }
      notifier.dispose();
    }
  });

  test('「顔ぶれを変える案」（育児担当の入れ替え）を選んでも、夫婦の相手まで休まない', () async {
    // 入れ替え案は種目の提案が選んだ顔ぶれをそのまま使っていたため、育児担当の
    // 相手も休み（夫婦4人とも休むこともあった）、次の試合で相手がまた休んでいた。
    // また「男女別」では、入れ替え案で妻2人が担当になると、次の試合で夫2人が
    // 担当になって種目が組めず、知らせていない人が連続で休むことがあった。
    // 男9・女10・3面（報告の構成）と、入れ替え案が出やすい男6・女5・2面で、
    // 自動設定の3方針すべてを確かめる。入れ替え案は、前に組んだペアが大きく
    // 減るときだけ出る。
    const men = ['相原', '牛尾', '櫻井', '篠原', '鈴木よな', '太郎', '西崎', '針生', 'ひろき'];
    const women = [
      '大西', '鈴木', 'やまかな', 'ちあき', 'なお', //
      '辻', 'なな', '松浦', 'ゆきほ', 'ゆな',
    ];
    const partners = {
      '鈴木よな': '鈴木',
      '鈴木': '鈴木よな',
      '太郎': 'やまかな',
      'やまかな': '太郎',
    };
    var offered = 0;
    final cases = [
      for (final (men, women, courts) in [(9, 10, 3), (6, 5, 2)])
        for (final policy in AutoCourtPolicy.values)
          for (var trial = 0; trial < (_extended ? 3 : 1); trial++)
            (men, women, courts, policy, trial),
    ];
    for (final (menCount, womenCount, courts, policy, trial) in cases) {
      final roster = [...men.take(menCount), ...women.take(womenCount)];
      final random = Random(trial);
      final ids = {
        for (final name in roster)
          name: List.generate(8, (_) => random.nextInt(16).toRadixString(16))
              .join(),
      };
      final playerRepo = base.MockPlayerRepository();
      Player member(String name, Gender gender) => Player(
            id: ids[name]!,
            name: name,
            yomigana: '',
            gender: gender,
            excludedPartnerId: ids[partners[name]],
          );
      playerRepo.players = [
        for (final name in men.take(menCount)) member(name, Gender.male),
        for (final name in women.take(womenCount)) member(name, Gender.female),
      ];
      final notifier = SessionNotifier(
        playerRepository: playerRepo,
        sessionRepository: base.MockSessionHistoryRepository(),
        courtSettingsRepository: base.MockCourtSettingsRepository(),
        matchMakingService: MatchMakingService(
          BalancedMatchAlgorithm(
            courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
              gameEvaluator: GameEvaluator(),
              seed: trial,
              iterationBudget: 2000,
            ),
          ),
          playerRepo,
        ),
      );
      await notifier.onPlayersUpdated();
      final settings = CourtSettings(
        List.filled(courts, MatchType.mixedDoubles),
        autoCourtCount: courts,
        autoCourtPolicy: policy,
        isAutoRecommendMode: true,
      );
      Set<String>? previousRest;
      var announced = <String>{};
      for (var round = 0; round < 10; round++) {
        var accepted = false;
        await notifier.generateSessionWithSettings(
          settings,
          confirmChildcareException: (_, __, additionalRests) async {
            accepted = true;
            announced = {for (final rest in additionalRests) rest.name};
            return true;
          },
          confirmRotationException: (_, __, ___) async => false,
        );
        final rest = {
          for (final player in notifier.sessions.last.restingPlayers)
            player.name,
        };
        final where =
            '$menCount/$womenCount ${policy.name} trial $trial round $round rest=$rest';
        if (accepted) {
          offered++;
          for (final MapEntry(key: a, value: b) in partners.entries) {
            expect(rest.containsAll([a, b]), isFalse, reason: where);
          }
        } else {
          announced = {};
        }
        if (previousRest != null) {
          expect(
            rest.intersection(previousRest).difference(announced),
            isEmpty,
            reason: 'rested twice: $where',
          );
        }
        previousRest = rest;
      }
      notifier.dispose();
    }
    expect(offered, greaterThan(0));
    // 18通り×10試合を実際に組むので、CI では既定の30秒を超えることがある。
  }, timeout: const Timeout(Duration(minutes: 3)));
}
