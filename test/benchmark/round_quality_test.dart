import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';

import 'round_quality.dart';
import 'validate_round.dart';

void main() {
  final roster = List.generate(
      8,
      (i) => Player(
          id: 'p$i',
          name: 'p$i',
          yomigana: '',
          gender: i < 4 ? Gender.male : Gender.female));
  Game game(MatchType type, int a, int b, int c, int d) =>
      Game(type, Team(roster[a], roster[b]), Team(roster[c], roster[d]));
  final md = game(MatchType.maleDoubles, 0, 1, 2, 3);
  final wd = game(MatchType.femaleDoubles, 4, 5, 6, 7);
  final xd = game(MatchType.mixedDoubles, 0, 4, 1, 5);

  test('休憩を挟んだ前回出場を基準に、役割を問わず2人と3人の重複を区別する', () {
    final quality = RoundQuality()..add(Session(1, [xd]), roster);
    expect(quality.report()['previousCourtComparisons'], 0);
    quality.add(Session(2, [game(MatchType.mixedDoubles, 2, 6, 3, 7)]), roster);
    quality.add(Session(3, [game(MatchType.mixedDoubles, 0, 6, 1, 4)]), roster);
    // 0・1・4は2人ずつ再会し、6は全員が入れ替わる。
    final first = quality.report();
    expect(first['previousCourtOverlapShare0'], 0.25);
    expect(first['previousCourtOverlapShare2'], 0.75);
    expect(first['previousCourtOverlapMeanSquare'], 3);
    quality.add(Session(4, [game(MatchType.mixedDoubles, 1, 6, 0, 4)]), roster);
    final result = quality.report();
    expect(result['previousCourtComparisons'], 8);
    expect(result['previousCourtOverlapShare3'], 0.5);
    expect(result['previousCourtOverlapMeanSquare'], 6);
  });

  test('5・10・15回時点の男女別カバー率をその時点の参加者で記録する', () {
    final quality = RoundQuality();
    for (var n = 1; n <= 5; n++) {
      quality
          .add(Session(n, [xd]), [roster[0], roster[1], roster[4], roster[5]]);
    }
    expect(quality.report(), isNot(contains('maleSameCourtCoverageAt10')));
    for (var n = 6; n <= 15; n++) {
      quality.add(Session(n, [n <= 10 ? md : wd]), roster);
    }
    final result = quality.report();
    expect(result['maleSameCourtCoverageAt5'], 1);
    expect(result['femaleSameCourtCoverageAt5'], 1);
    expect(result['maleSameCourtCoverageAt10'], 1);
    expect(result['femaleSameCourtCoverageAt10'], closeTo(1 / 6, 1e-9));
    expect(result['femaleSameCourtCoverageAt15'], 1);
    expect(result['sameGenderSlotCoverageMeanAt5'], 1);
    expect(result['sameGenderSlotCoverageMeanAt10'], closeTo(7 / 9, 1e-9));
    expect(result['sameGenderSlotCoverageBottomDecileAt10'], 1 / 3);
    expect(result['sameGenderSlotCoverageBottomDecileAt15'], 1);
  });

  test('同性枠の網羅率は固定ダブルスの実際の構成と味方・対戦相手を数える', () {
    final quality = RoundQuality()
      ..add(Session(1, [game(MatchType.fixedDoubles, 0, 1, 2, 6)]), roster)
      ..add(Session(2, [xd]), roster);
    for (var n = 3; n <= 5; n++) {
      quality.add(Session(n, []), roster);
    }

    final result = quality.report();
    expect(result['sameGenderSlotCoverageMeanAt5'], closeTo(13 / 15, 1e-9));
    expect(result['sameGenderSlotCoverageBottomDecileAt5'], 2 / 3);
  });

  test('同じコートの同性ペアは種目とチームをまたいで集計する', () {
    final result = (RoundQuality()
          ..add(Session(1, [xd]), roster)
          ..add(Session(2, [md]), roster)
          ..add(Session(3, [md]), roster))
        .report();

    expect(result['maleSameCourtCoverageAuc'], closeTo(13 / 18, 1e-10));
    expect(result['maleSameCourtFinalCoverage'], 1);
    expect(result['maleSameCourtFirstCompleteRound'], 2);
    expect(result['maleSameCourtComplete'], 1);
    expect(result['maleSameCourtCountSpread'], 1);
    expect(result['maleSameCourtMinPlayerCoverage'], 1);
    expect(result['maleSameCourtCompletePlayerShare'], 1);
    expect(result['allSameCourtMinPlayerCoverage'], 0);
    expect(result['femaleSameCourtFinalCoverage'], closeTo(1 / 6, 1e-10));
    expect(result['femaleSameCourtFirstCompleteRound'], 0);
    expect(result['femaleSameCourtComplete'], 0);
    expect(result['femaleSameCourtCountSpread'], 1);
  });

  test('全ペアがそろったラウンドの番号を性別ごとに記録する', () {
    final result = (RoundQuality()
          ..add(Session(2, [xd]), roster)
          ..add(Session(4, [md]), roster)
          ..add(Session(7, [wd]), roster))
        .report();

    expect(result['maleSameCourtFirstCompleteRound'], 4);
    expect(result['femaleSameCourtFirstCompleteRound'], 7);
    expect(result['crossSameCourtFirstCompleteRound'], 0);
    expect(result['allSameCourtFirstCompleteRound'], 0);
  });

  test('同時に参加できないペアと相互除外ペアを分母から除く', () {
    final attendance = [
      roster[0].copyWith(excludedPartnerId: 'p1'),
      roster[1].copyWith(excludedPartnerId: 'p0'),
      roster[2],
      roster[3].copyWith(lateArrivalRound: 2),
    ];
    final result = (RoundQuality()
          ..add(Session(1, [], childcarePlayerIds: {'p0'}), attendance)
          ..add(Session(2, []), [
            ...attendance.take(2),
            attendance[2].copyWith(isEarlyDeparture: true),
            attendance[3],
          ]))
        .report();

    expect(result['maleSameCourtEligiblePairs'], 4);
    expect(result['maleSameCourtFinalCoverage'], 0);
    expect(result['femaleSameCourtEligiblePairs'], 0);
    expect(result['femaleSameCourtComplete'], 0);
  });

  test('選手別の網羅率は未経験の相手を含み、対象の相手がいない選手を除く', () {
    final sitting = roster[0].copyWith(id: 'p8');
    final alone = roster[0].copyWith(id: 'p9');
    final result = (RoundQuality()
          ..add(Session(1, [md]), roster.take(4).toList())
          ..add(Session(2, []), [roster[0], sitting])
          ..add(Session(3, []), [alone]))
        .report();

    expect(result['maleSameCourtMinPlayerCoverage'], 0);
    expect(result['maleSameCourtCompletePlayerShare'], 3 / 5);
    expect(result['allSameCourtMinPlayerCoverage'], 0);
    expect(result['allSameCourtCompletePlayerShare'], 3 / 5);
    expect(result['crossSameCourtMinPlayerCoverage'], 0);
    expect(result['crossSameCourtCompletePlayerShare'], 0);
  });

  test('交互の固定化と、ペアを変えた同じ4人を数える', () {
    final q = RoundQuality()
      ..add(Session(1, [md]), roster)
      ..add(Session(2, [wd]), roster)
      ..add(Session(3, [game(MatchType.maleDoubles, 1, 2, 3, 0)]), roster);
    final result = q.report();
    expect(result['maleTwoRoundRepeats'], 1);
    expect(result['femaleTwoRoundRepeats'], 0);
    expect(result['sameGenderRosterRepeats'], 0);
    expect(result['repeatedQuartets'], 1);
    expect(result['uniqueTeammatePairs'], 6);
    expect(result['uniqueOpponentPairs'], 10);
    expect(result['appearanceMeanAbsoluteDeviation'], 0.5);
    expect(result['genderAppearanceGap'], 1);
  });

  test('混合1面の6組は味方も対戦も各1回、別コートや休憩を含む未経験の組は0回', () {
    final result = (RoundQuality()..add(Session(1, [xd]), roster)).report();
    expect(result['allSameCourtEligiblePairs'], 28);
    expect(result['crossSameCourtEligiblePairs'], 16);
    expect(result['crossSameCourtMean'], 0.25);
    expect(result['crossSameCourtStdDev'], closeTo(0.4330127019, 1e-8));
    expect(result['allSameCourtMean'], closeTo(6 / 28, 1e-8));
    expect(result['allSameCourtCountSpread'], 1);
  });

  test('全員が同じ種目でも練習全体の混合枠の偏りを検知する', () {
    final q = RoundQuality()
      ..add(Session(1, [md, wd]), roster)
      ..add(Session(2, [xd]), roster);
    expect(q.report()['mixedMeanAbsoluteDeviation'], 0);
    expect(
        q.report()['sessionMixedMeanAbsoluteDeviation'], closeTo(1 / 3, 1e-10));
  });

  test('前回の休みと今回の男女別出場枠から連続休みの下限を測る', () {
    final q = RoundQuality()..add(Session(1, [md]), roster);
    expect(q.report()['consecutiveRestFloor'], 0);
    q.add(Session(2, [xd]), roster);
    expect(q.report()['consecutiveRestFloor'], 2);
    expect(q.report()['consecutiveRestAboveFloor'], 0);
    q.add(Session(3, [xd]), roster);
    expect(q.report()['consecutiveRestFloor'], 2);
    expect(q.report()['consecutiveRestAboveFloor'], 4);
    q.add(Session(5, [xd]), roster);
    expect(q.report()['consecutiveRestEvents'], 6);
  });

  test('個人ごとに参加中の到達率を平均してから下位層を選ぶ', () {
    final q = RoundQuality()
      ..add(Session(1, [md]), roster)
      ..add(Session(2, [wd]), roster);
    expect(q.report()['sameGenderPersonalAucPlayers'], 8);
    expect(q.report()['sameGenderPersonalAucBottomDecile'], 0.5);

    final late = RoundQuality()
      ..add(Session(1, [md]), roster.take(4).toList())
      ..add(Session(2, [wd]), roster);
    expect(late.report()['sameGenderPersonalAucBottomDecile'], 1);
  });

  test('育児担当と一時休みを連続休みから除く', () {
    final q = RoundQuality()
      ..add(Session(1, [md]), roster)
      ..add(Session(2, [md], childcarePlayerIds: {'p4'}),
          [...roster.take(7), roster.last.copyWith(isMustRest: true)]);
    expect(q.report()['consecutiveRestEvents'], 2);
    expect(q.report()['consecutiveRestFloor'], 2);
    expect(q.report()['maxRestStreak'], 2);
    expect(q.report()['consecutiveWaitsIncludingChildcare'], 3);
    q.add(Session(3, [md]), roster);
    expect(q.report()['consecutiveWaitsIncludingChildcare'], 6);
    expect(q.report()['longestWaitIncludingChildcare'], 3);
    q.add(Session(5, [md]), roster);
    expect(q.report()['consecutiveWaitsIncludingChildcare'], 6);
  });

  test('相互除外のペアと他の参加者の出場機会を分けて測る', () {
    final pairedRoster = [
      roster[0].copyWith(excludedPartnerId: 'p1'),
      roster[1].copyWith(excludedPartnerId: 'p0'),
      ...roster.skip(2).take(4),
    ];
    final q = RoundQuality()
      ..add(
          Session(1, [game(MatchType.fixedDoubles, 0, 3, 4, 5)],
              childcarePlayerIds: {'p1'}),
          pairedRoster)
      ..add(
          Session(2, [game(MatchType.fixedDoubles, 1, 2, 4, 5)],
              childcarePlayerIds: {'p0'}),
          pairedRoster)
      ..add(
          Session(3, [game(MatchType.fixedDoubles, 0, 2, 3, 5)],
              childcarePlayerIds: {'p1'}),
          pairedRoster)
      ..add(
          Session(4, [game(MatchType.fixedDoubles, 1, 2, 3, 4)],
              childcarePlayerIds: {'p0'}),
          pairedRoster);

    expect(q.report()['constrainedAppearanceDeviation'], 0);
    expect(
        q.report()['appearanceMeanAbsoluteDeviation'], closeTo(4 / 15, 1e-10));
  });

  test('実際の固定ペアを除き、ペアの最多回数と連続ラウンドでの再会を数える', () {
    final pairedRoster = [
      roster[0].copyWith(sameGenderPartnerId: 'p1', mixedPartnerId: 'p4'),
      roster[1].copyWith(sameGenderPartnerId: 'p0'),
      ...roster.skip(2).take(2),
      roster[4].copyWith(mixedPartnerId: 'p0'),
      ...roster.skip(5),
    ];
    final reversedMixed = game(MatchType.mixedDoubles, 5, 1, 4, 0);
    final mixedResult = (RoundQuality()
          ..add(Session(1, [xd]), pairedRoster)
          ..add(Session(2, [reversedMixed]), pairedRoster)
          ..add(Session(4, [xd]), pairedRoster))
        .report();
    expect(mixedResult['uniqueTeammatePairs'], 2);
    expect(mixedResult['uniqueOpponentPairs'], 4);
    expect(mixedResult['peakNonfixedTeammateCount'], 3);
    expect(mixedResult['peakOpponentCount'], 3);
    expect(mixedResult['consecutiveNonfixedTeammateRepeats'], 1);
    expect(mixedResult['consecutiveOpponentRepeats'], 4);

    final sameGenderResult = (RoundQuality()
          ..add(Session(1, [md]), pairedRoster)
          ..add(Session(2, [md]), pairedRoster))
        .report();
    expect(sameGenderResult['consecutiveNonfixedTeammateRepeats'], 1);

    final openDoubles = game(MatchType.fixedDoubles, 0, 1, 2, 3);
    final openResult = (RoundQuality()
          ..add(Session(1, [openDoubles]), pairedRoster)
          ..add(Session(2, [openDoubles]), pairedRoster))
        .report();
    expect(openResult['consecutiveNonfixedTeammateRepeats'], 2);
  });

  test('味方と対戦相手の網羅率は混合ダブルスの性別ごとの枠で調整する', () {
    final mixedRoster = [roster[0], roster[1], roster[4], roster[5]];
    final result = (RoundQuality()
          ..add(Session(1, [xd]), mixedRoster)
          ..add(Session(2, [xd]), mixedRoster))
        .report();

    expect(result['teammateSlotCoverageMean'], 1 / 2);
    expect(result['teammateSlotCoverageBottomDecile'], 1 / 2);
    expect(result['opponentSlotCoverageMean'], 2 / 3);
    expect(result['opponentSlotCoverageBottomDecile'], 2 / 3);
  });

  test('実際の固定ペア枠を味方の網羅率から除き、対戦相手には含める', () {
    final pairedRoster = [
      roster[0].copyWith(sameGenderPartnerId: 'p1'),
      roster[1].copyWith(sameGenderPartnerId: 'p0'),
      ...roster.skip(2),
    ];
    final result = (RoundQuality()
          ..add(Session(1, [md]), pairedRoster)
          ..add(Session(2, [game(MatchType.maleDoubles, 0, 2, 1, 3)]),
              pairedRoster))
        .report();

    expect(result['teammateSlotCoverageMean'], 1);
    expect(result['teammateSlotCoverageBottomDecile'], 1);
    expect(result['opponentSlotCoverageMean'], 1);
    expect(result['opponentSlotCoverageBottomDecile'], 1);
  });

  test('対戦相手の網羅率は参加できるラウンドと相互除外を考慮する', () {
    final attendance = [
      roster[0].copyWith(excludedPartnerId: 'excluded'),
      ...roster.skip(1).take(3),
      roster[0].copyWith(id: 'excluded'),
      roster[0].copyWith(id: 'late', lateArrivalRound: 3),
      roster[0].copyWith(id: 'on-duty'),
      roster[0].copyWith(id: 'approved'),
    ];
    final quality = RoundQuality();
    for (var round = 1; round <= 2; round++) {
      quality.add(
          Session(round, [md],
              childcarePlayerIds: {'on-duty'}, approvedRestIds: {'approved'}),
          attendance);
    }

    final result = quality.report();
    expect(result['opponentSlotCoverageMean'], closeTo(13 / 24, 1e-9));
    expect(result['opponentSlotCoverageBottomDecile'], 1 / 2);
  });

  test('面をまたぐ重複は失敗にする', () {
    expect(
        () => validateRound(Session(1, [md, xd]), roster, [md.type, xd.type]),
        throwsA(isA<TestFailure>()));
  });
}
