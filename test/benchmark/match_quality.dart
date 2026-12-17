// ベンチマーク結果を標準出力に書き出すため print を使う。
// ignore_for_file: avoid_print

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/repository/player_repository/player_repository.dart';
import 'package:game_member_generator/domain/services/match_generation_planner.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

import 'alternative_quality.dart';
import 'round_quality.dart';
import 'score_trials.dart';
import 'validate_round.dart';

class _Roster extends Fake implements PlayerRepository {
  _Roster(this.players);
  final List<Player> players;
  @override
  Future<List<Player>> getActive() async => players;
}

const _scoreDebug = bool.fromEnvironment('COURT_SCORE_DEBUG');
const _debugRound = int.fromEnvironment('COURT_SCORE_ROUND', defaultValue: 8);
const _debugSeed = int.fromEnvironment('COURT_SCORE_SEED', defaultValue: 11);
const _debugFirst =
    String.fromEnvironment('COURT_SCORE_FIRST', defaultValue: 'f1');
const _debugSecond =
    String.fromEnvironment('COURT_SCORE_SECOND', defaultValue: 'f9');

List<String> _courtIds(Game game) => [
      game.teamA.player1.id,
      game.teamA.player2.id,
      game.teamB.player1.id,
      game.teamB.player2.id,
    ];

String _rosterKey(List<Game> games) {
  final byType = <String, List<String>>{};
  for (final game in games) {
    (byType[game.type.name] ??= []).addAll(_courtIds(game));
  }
  return jsonEncode({
    for (final type in byType.keys.toList()..sort())
      type: byType[type]!..sort(),
  });
}

bool _shareCourt(List<Game> games) => games.any(
    (game) => _courtIds(game).toSet().containsAll([_debugFirst, _debugSecond]));

String _courtKey(List<Game> games) => jsonEncode([
      for (final game in games)
        '${game.type.name}:${(_courtIds(game)..sort()).join(",")}',
    ]..sort());

enum _Scenario {
  odd(13, 12, AutoCourtPolicy.genderSeparated),
  crowded(14, 12, AutoCourtPolicy.genderSeparated),
  childcare(12, 12, AutoCourtPolicy.balance),
  fixed(10, 10, AutoCourtPolicy.balance),
  alternating(10, 10, AutoCourtPolicy.mix),
  mixed(10, 10, AutoCourtPolicy.mix),
  changes(11, 10, AutoCourtPolicy.balance),
  fallback(11, 1, AutoCourtPolicy.balance),
  courts1(7, 5, AutoCourtPolicy.balance, courts: 1),
  courts2(9, 8, AutoCourtPolicy.balance, courts: 2),
  courts3(14, 13, AutoCourtPolicy.balance),
  courts4(16, 15, AutoCourtPolicy.balance, courts: 4),
  courts6(19, 18, AutoCourtPolicy.balance, courts: 6),
  roster18(10, 8, AutoCourtPolicy.balance),
  roster21(11, 10, AutoCourtPolicy.balance),
  roster23(12, 11, AutoCourtPolicy.balance),
  roster24(12, 12, AutoCourtPolicy.balance),
  roster36(18, 18, AutoCourtPolicy.balance),
  allMen(21, 0, AutoCourtPolicy.balance),
  allWomen(0, 21, AutoCourtPolicy.balance),
  compound(14, 13, AutoCourtPolicy.balance),
  courtOpportunity(9, 11, AutoCourtPolicy.balance),
  varyingCourts(16, 15, AutoCourtPolicy.balance),
  reversed(13, 12, AutoCourtPolicy.genderSeparated),
  full(6, 6, AutoCourtPolicy.balance),
  small(8, 8, AutoCourtPolicy.balance),
  mid(10, 11, AutoCourtPolicy.balance),
  skew(16, 8, AutoCourtPolicy.balance),
  large(16, 16, AutoCourtPolicy.balance, courts: 4);

  const _Scenario(this.men, this.women, this.policy, {this.courts = 3});
  final int men, women, courts;
  final AutoCourtPolicy policy;

  bool get isExtended => index > fallback.index;
  bool get hasChildcare => this == childcare || this == compound;
  String? get lateArrivalId => switch (this) {
        changes => 'm0',
        compound => 'm8',
        _ => null,
      };

  int courtCount(int round) =>
      this == varyingCourts ? [2, 3, 4, 3][(round - 1) % 4] : courts;

  List<Player> roster(int round) {
    final players = [
      for (final gender in Gender.values)
        for (var i = 0; i < (gender == Gender.male ? men : women); i++)
          player(gender, i, round),
    ];
    return this == reversed ? players.reversed.toList() : players;
  }

  Player player(Gender gender, int i, int round) {
    final male = gender == Gender.male;
    final id = male ? 'm$i' : 'f$i';
    final partner = male ? 'f$i' : 'm$i';
    final hasMixedPartner = this == courtOpportunity
        ? i == 4
        : this == compound
            ? i == 6 || i == 7
            : (this == fixed || this == mixed) && i < 3;
    final excludedPartner = this == courtOpportunity && i < 2
        ? partner
        : hasChildcare && i < 3
            ? partner
            : null;
    final debugParentPair = _scoreDebug && this == courtOpportunity && male;
    return Player(
        id: id,
        name: id,
        yomigana: '',
        gender: gender,
        excludedPartnerId: excludedPartner,
        mixedPartnerId: hasMixedPartner ? partner : null,
        sameGenderPartnerId: debugParentPair
            ? {'m0': 'm4', 'm4': 'm0'}[id]
            : (this == fixed || this == compound) && (i == 4 || i == 5) ||
                    this == courtOpportunity && male && (i == 4 || i == 5)
                ? '${id[0]}${9 - i}'
                : null,
        lateArrivalRound: id == lateArrivalId ? 6 : null,
        isMustRest: this == changes && id == 'm1' && round == 9,
        isEarlyDeparture: this == changes && id == 'f0' && round >= 17);
  }
}

const rounds = int.fromEnvironment('ROUNDS', defaultValue: 30);
const seeds = [
  11,
  23,
  37,
  if (bool.fromEnvironment('LONG_SAMPLE')) ...[
    41,
    43,
    47,
    53,
    59,
    61,
    67,
    71,
    73,
    79,
    83,
    89,
    97,
    101,
    103,
    107,
    109,
    113,
    127,
    131,
    137,
    139,
    149,
    151,
    157,
    163,
    167,
  ],
];
const _scenarioFilter = String.fromEnvironment('SCENARIO');
const _extended = bool.fromEnvironment('EXTENDED');
const _strategyFilter = String.fromEnvironment('STRATEGY');
const _iterationBudget = bool.hasEnvironment('ITERATION_BUDGET')
    ? int.fromEnvironment('ITERATION_BUDGET')
    : null;

enum _Strategy {
  normal,
  always,
  everyThird,
  decline;

  bool accepts(int offerNumber) => switch (this) {
        normal || decline => false,
        always => true,
        everyThird => offerNumber % 3 == 0,
      };
}

Future<void> _simulate(_Scenario scenario, int seed, _Strategy strategy) async {
  final history = <Session>[];
  final quality = RoundQuality();
  final alternativeQuality = AlternativeQuality();
  final watch = Stopwatch();
  var fingerprint = 0;
  var offers = 0;
  var acceptedOffers = 0;
  String? declinedConfiguration;
  final additionalRestsByPlayer = <String, int>{};
  var maxAdditionalRestStreak = 0;
  final counts = <String, int>{};
  final bothPlayed = <(String, String), int>{};
  final sameCourt = <(String, String), int>{};
  for (var round = 1; round <= rounds; round++) {
    final roster = scenario.roster(round);
    final trace = _scoreDebug && seed == _debugSeed && round == _debugRound;
    final bestTogether = <String, Map<String, Object>>{};
    final bestByCourt = <String, Map<String, Object>>{};

    final service = MatchMakingService(
        BalancedMatchAlgorithm(
            courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
                gameEvaluator:
                    const bool.fromEnvironment('HALF_COURT_OPPONENTS')
                        ? HalfCourtOpponents()
                        : GameEvaluator(),
                seed: seed * 1000 + round,
                iterationBudget: _iterationBudget,
                onDebugScore: !trace
                    ? null
                    : (candidate, base, costs) {
                        void record(
                            Map<String, Map<String, Object>> destination,
                            String key) {
                          if (candidate.score >=
                              ((destination[key]?['score'] as double?) ??
                                  double.infinity)) {
                            return;
                          }
                          destination[key] = {
                            'score': candidate.score,
                            'base': base,
                            'costs': costs(),
                            'courts': [
                              for (final game in candidate.games)
                                _courtIds(game)
                            ],
                          };
                        }

                        record(bestByCourt, _courtKey(candidate.games));
                        if (_shareCourt(candidate.games)) {
                          record(bestTogether, _rosterKey(candidate.games));
                        }
                      })),
        _Roster(roster));
    final planner = MatchGenerationPlanner(service.generateMatchSession);
    final started = watch.elapsedMicroseconds;
    watch.start();
    final standardPool = PlayerStatsCalculator()
        .buildPool(allPlayers: roster, sessions: history);
    final pool = const bool.fromEnvironment('BLEND_SLOT_DEFICIT')
        ? blendSlotDeficit(standardPool)
        : standardPool;
    final policy = scenario == _Scenario.alternating && round.isEven
        ? AutoCourtPolicy.genderSeparated
        : scenario.policy;
    final courtCount = scenario.courtCount(round);
    final rec = planner.recommendAutoCourts(pool, history, courtCount, policy)!;
    final options = (await planner.plan(
        settings: CourtSettings(rec.matchTypes,
            autoCourtPolicy: policy, isAutoRecommendMode: true),
        pool: pool,
        history: history,
        isCurrent: () => true,
        recommendation: rec,
        // Only the UI decline strategy carries the suppression state between rounds.
        declinedRotationConfiguration: declinedConfiguration,
        offerRotationAlternative: _strategyFilter.isNotEmpty,
        offerChildcareAlternative: _strategyFilter.isNotEmpty))!;
    final alternative = options.alternative;
    if (strategy == _Strategy.decline) {
      if (declinedConfiguration != null &&
          declinedConfiguration == options.declinedRotationConfiguration) {
        expect(alternative, isNull, reason: 'round $round repeated offer');
      }
      declinedConfiguration = options.declinedRotationConfiguration;
    }
    if (alternative != null) {
      final normalRests =
          options.normal.result.restingPlayers.map((p) => p.id).toSet();
      final alternativeRests =
          alternative.option.result.restingPlayers.map((p) => p.id).toSet();
      final expectedAdditionalRests = {
        for (final player in pool.active.filterAvailable().all)
          if (player.stats.consecutiveRests > 0 &&
              !normalRests.contains(player.id) &&
              alternativeRests.contains(player.id))
            player.id: player.stats.consecutiveRests + 1,
      };
      expect(expectedAdditionalRests, isNotEmpty);
      expect(
        alternative.additionalRests.map((rest) => (rest.playerId, rest.rounds)),
        unorderedEquals(expectedAdditionalRests.entries
            .map((rest) => (rest.key, rest.value))),
        reason: 'round $round additional rests',
      );
      if (alternative.kind == MatchAlternativeKind.childcare) {
        expect(alternative.additionalRests.single.rounds, 2);
      }
    }
    var plan = options.normal;
    var approvedRestIds = const <String>{};
    if (alternative != null && strategy.accepts(++offers)) {
      plan = alternative.option;
      approvedRestIds =
          alternative.additionalRests.map((rest) => rest.playerId).toSet();
      acceptedOffers++;
      for (final rest in alternative.additionalRests) {
        additionalRestsByPlayer.update(rest.playerId, (n) => n + 1,
            ifAbsent: () => 1);
        if (rest.rounds > maxAdditionalRestStreak) {
          maxAdditionalRestStreak = rest.rounds;
        }
      }
    }
    watch.stop();
    if (const bool.fromEnvironment('SEARCH_PROFILE')) {
      print('ROUND_US ${watch.elapsedMicroseconds - started}');
    }
    if (alternative != null) {
      alternativeQuality.offer(
        normal: options.normal.result.games,
        alternative: alternative.option.result.games,
        additionalConsecutiveRests: alternative.additionalRests.length,
      );
    }
    final session = Session(round, plan.result.games,
        approvedRestIds: approvedRestIds,
        restingPlayers: plan.result.restingPlayers,
        childcarePlayerIds: plan.childcareIds);
    expect(session.games, hasLength(courtCount), reason: 'round $round');
    validateRound(session, roster, plan.settings.matchTypes);
    if (policy == AutoCourtPolicy.genderSeparated) {
      expect(plan.settings.matchTypes,
          everyElement(isIn([MatchType.maleDoubles, MatchType.femaleDoubles])));
    } else if (policy == AutoCourtPolicy.mix) {
      expect(plan.settings.matchTypes, everyElement(MatchType.mixedDoubles));
    }
    if (scenario.lateArrivalId != null && round == 6) {
      expect(session.restingPlayers.map((p) => p.id),
          isNot(contains(scenario.lateArrivalId)));
    }
    if (scenario.hasChildcare) {
      expect(session.childcarePlayerIds, hasLength(3));
    }
    if (trace) {
      print('COURT_SCORE ${jsonEncode({
            'seed': seed,
            'round': round,
            'pair': [_debugFirst, _debugSecond],
            'rosterByType': jsonDecode(_rosterKey(session.games)),
            'selected': bestByCourt[_courtKey(session.games)],
            'bestTogether': bestTogether[_rosterKey(session.games)],
          })}');
    }
    history.add(session);
    if (scenario == _Scenario.courtOpportunity) {
      final courts = [
        for (final game in session.games)
          [
            game.teamA.player1.id,
            game.teamA.player2.id,
            game.teamB.player1.id,
            game.teamB.player2.id,
          ],
      ];
      for (var first = 0; first < scenario.women; first++) {
        for (var second = first + 1; second < scenario.women; second++) {
          final pair = ('f$first', 'f$second');
          final firstPlayed = courts.any((court) => court.contains(pair.$1));
          final secondPlayed = courts.any((court) => court.contains(pair.$2));
          if (firstPlayed && secondPlayed) {
            bothPlayed.update(pair, (count) => count + 1, ifAbsent: () => 1);
          }
          if (courts.any(
              (court) => court.contains(pair.$1) && court.contains(pair.$2))) {
            sameCourt.update(pair, (count) => count + 1, ifAbsent: () => 1);
          }
        }
      }
    }
    quality.add(session, roster);
    if (_strategyFilter.isNotEmpty) {
      alternativeQuality.addPlayedRound(session.games);
    }
    for (final game in session.games) {
      counts.update(game.type.name, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final byte in utf8.encode(jsonEncode(session.toJson()))) {
      fingerprint = (31 * fingerprint + byte) & 0x7fffffff;
    }
  }
  expect(
      acceptedOffers,
      switch (strategy) {
        _Strategy.normal || _Strategy.decline => 0,
        _Strategy.always => offers,
        _Strategy.everyThird => offers ~/ 3,
      });
  print(jsonEncode({
    'scenario': scenario.name,
    'seed': seed,
    if (_strategyFilter.isNotEmpty) ...{
      'strategy': strategy.name,
      'offers': offers,
      'acceptedOffers': acceptedOffers,
      ...alternativeQuality.report(),
      'additionalRestEvents':
          additionalRestsByPlayer.values.fold<int>(0, (a, b) => a + b),
      'additionalRestsByPlayer': additionalRestsByPlayer,
      'maxAdditionalRestStreak': maxAdditionalRestStreak,
    },
    'courts': counts,
    ...quality.report(),
    'fingerprint': fingerprint,
    'ms': watch.elapsedMilliseconds
  }));
  if (scenario == _Scenario.courtOpportunity) {
    final neverTogether = [
      for (var first = 0; first < scenario.women; first++)
        for (var second = first + 1; second < scenario.women; second++)
          if (!sameCourt.containsKey(('f$first', 'f$second')))
            'f$first,f$second:${bothPlayed[('f$first', 'f$second')] ?? 0}',
    ];
    print('COURT_OPPORTUNITY seed=$seed neverShared=${neverTogether.length} '
        'pairs=${neverTogether.join(' ')}');
    if (!_scoreDebug && rounds == 15 && _strategyFilter.isEmpty) {
      final missed = bothPlayed.keys
          .where((pair) => !sameCourt.containsKey(pair))
          .toList();
      expect(bothPlayed, isNotEmpty);
      if (_iterationBudget == 2000) {
        // アプリの探索予算では同席率と、一人に未同席が集中しないことを検証。
        expect(missed.length / bothPlayed.length, lessThanOrEqualTo(0.03),
            reason: 'Missed meetings for seed $seed: $missed');
        final players = [
          for (final pair in missed) ...[pair.$1, pair.$2]
        ];
        expect(players.toSet(), hasLength(players.length),
            reason: 'Multiple missed meetings for one player: $missed');
      } else if (_iterationBudget == 10000 || _iterationBudget == null) {
        expect(missed, isEmpty,
            reason: 'Every pair of women with a shared attendance opportunity '
                'should share a court within 15 rounds for seed $seed');
      }
    }
  }
}

void main() {
  final scenarios = _scenarioFilter.isEmpty
      ? _Scenario.values.where((scenario) => _extended || !scenario.isExtended)
      : [_Scenario.values.byName(_scenarioFilter)];
  final strategies = switch (_strategyFilter) {
    '' => [_Strategy.normal],
    'all' => _Strategy.values,
    _ => [_Strategy.values.byName(_strategyFilter)],
  };
  if ((_iterationBudget ?? 1) <= 0) {
    throw ArgumentError.value(_iterationBudget, 'ITERATION_BUDGET');
  }
  const sampleCount = int.fromEnvironment('SAMPLE_COUNT');
  if (sampleCount < 0) throw ArgumentError.value(sampleCount, 'SAMPLE_COUNT');
  final sample =
      sampleCount == 0 ? seeds : List.generate(sampleCount, (i) => 11 + i);
  for (final scenario in scenarios) {
    for (final seed in sample) {
      for (final strategy in strategies) {
        final name = '${scenario.name} seed=$seed';
        test(_strategyFilter.isEmpty ? name : '$name strategy=${strategy.name}',
            () => _simulate(scenario, seed, strategy),
            timeout: const Timeout(Duration(minutes: 10)));
      }
    }
  }
}
