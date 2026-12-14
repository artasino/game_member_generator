// ベンチマーク結果を標準出力に書き出すため print を使う。
// ignore_for_file: avoid_print

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/balanced_match_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/court_assignment/stochastic_court_assignment_algorithm.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/repository/player_repository/player_repository.dart';
import 'package:game_member_generator/domain/services/match_generation_planner.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

import 'round_quality.dart';
import 'validate_round.dart';

class _Roster extends Fake implements PlayerRepository {
  _Roster(this.players);
  final List<Player> players;
  @override
  Future<List<Player>> getActive() async => players;
}

enum _Scenario {
  odd(13, 12, AutoCourtPolicy.genderSeparated),
  crowded(14, 12, AutoCourtPolicy.genderSeparated),
  childcare(12, 12, AutoCourtPolicy.balance),
  fixed(10, 10, AutoCourtPolicy.balance),
  alternating(10, 10, AutoCourtPolicy.mix),
  mixed(10, 10, AutoCourtPolicy.mix),
  changes(11, 10, AutoCourtPolicy.balance),
  fallback(11, 1, AutoCourtPolicy.balance);

  const _Scenario(this.men, this.women, this.policy);
  final int men, women;
  final AutoCourtPolicy policy;

  List<Player> roster(int round) => [
        for (final gender in Gender.values)
          for (var i = 0; i < (gender == Gender.male ? men : women); i++)
            player(gender, i, round),
      ];

  Player player(Gender gender, int i, int round) {
    final male = gender == Gender.male;
    final id = male ? 'm$i' : 'f$i';
    final partner = male ? 'f$i' : 'm$i';
    return Player(
        id: id,
        name: id,
        yomigana: '',
        gender: gender,
        excludedPartnerId: this == childcare && i < 3 ? partner : null,
        mixedPartnerId:
            (this == fixed || this == mixed) && i < 3 ? partner : null,
        sameGenderPartnerId:
            this == fixed && (i == 4 || i == 5) ? '${id[0]}${9 - i}' : null,
        lateArrivalRound: this == changes && id == 'm0' ? 6 : null,
        isMustRest: this == changes && id == 'm1' && round == 9,
        isEarlyDeparture: this == changes && id == 'f0' && round >= 17);
  }
}

const rounds = int.fromEnvironment('ROUNDS', defaultValue: 30);
const seeds = [11, 23, 37];
const _scenarioFilter = String.fromEnvironment('SCENARIO');
const _strategyFilter = String.fromEnvironment('STRATEGY');
const _iterationBudget = bool.hasEnvironment('ITERATION_BUDGET')
    ? int.fromEnvironment('ITERATION_BUDGET')
    : null;

enum _Strategy {
  normal,
  always,
  everyThird;

  bool accepts(int offerNumber) => switch (this) {
        normal => false,
        always => true,
        everyThird => offerNumber % 3 == 0,
      };
}

Future<void> _simulate(_Scenario scenario, int seed, _Strategy strategy) async {
  final history = <Session>[];
  final quality = RoundQuality();
  final watch = Stopwatch();
  var fingerprint = 0;
  var offers = 0;
  var acceptedOffers = 0;
  final additionalRestsByPlayer = <String, int>{};
  var maxAdditionalRestStreak = 0;
  final counts = <String, int>{};
  for (var round = 1; round <= rounds; round++) {
    final roster = scenario.roster(round);
    final service = MatchMakingService(
        BalancedMatchAlgorithm(
            courtAssignmentAlgorithm: StochasticCourtAssignmentAlgorithm(
                gameEvaluator: GameEvaluator(),
                seed: seed * 1000 + round,
                iterationBudget: _iterationBudget)),
        _Roster(roster));
    final planner = MatchGenerationPlanner(service.generateMatchSession);
    watch.start();
    final pool = PlayerStatsCalculator()
        .buildPool(allPlayers: roster, sessions: history);
    final policy = scenario == _Scenario.alternating && round.isEven
        ? AutoCourtPolicy.genderSeparated
        : scenario.policy;
    final rec = planner.recommendAutoCourts(pool, history, 3, policy)!;
    final options = (await planner.plan(
        settings: CourtSettings(rec.matchTypes,
            autoCourtPolicy: policy, isAutoRecommendMode: true),
        pool: pool,
        history: history,
        isCurrent: () => true,
        recommendation: rec,
        // Each strategy sees all offers, independent of UI decline suppression.
        offerRotationAlternative: _strategyFilter.isNotEmpty,
        offerChildcareAlternative: _strategyFilter.isNotEmpty))!;
    final alternative = options.alternative;
    var plan = options.normal;
    if (alternative != null && strategy.accepts(++offers)) {
      plan = alternative.option;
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
    final session = Session(round, plan.result.games,
        restingPlayers: plan.result.restingPlayers,
        childcarePlayerIds: plan.childcareIds);
    expect(session.games, hasLength(3), reason: 'round $round');
    validateRound(session, roster, plan.settings.matchTypes);
    if (policy == AutoCourtPolicy.genderSeparated) {
      expect(plan.settings.matchTypes,
          everyElement(isIn([MatchType.maleDoubles, MatchType.femaleDoubles])));
    } else if (policy == AutoCourtPolicy.mix) {
      expect(plan.settings.matchTypes, everyElement(MatchType.mixedDoubles));
    }
    if (scenario == _Scenario.changes && round == 6) {
      expect(session.restingPlayers.map((p) => p.id), isNot(contains('m0')));
    }
    if (scenario == _Scenario.childcare) {
      expect(session.childcarePlayerIds, hasLength(3));
    }
    history.add(session);
    quality.add(session, roster);
    for (final game in session.games) {
      counts.update(game.type.name, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final byte in utf8.encode(jsonEncode(session.toJson()))) {
      fingerprint = (31 * fingerprint + byte) & 0x7fffffff;
    }
  }
  print(jsonEncode({
    'scenario': scenario.name,
    'seed': seed,
    if (_strategyFilter.isNotEmpty) ...{
      'strategy': strategy.name,
      'offers': offers,
      'acceptedOffers': acceptedOffers,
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
}

void main() {
  final scenarios = _scenarioFilter.isEmpty
      ? _Scenario.values
      : [_Scenario.values.byName(_scenarioFilter)];
  final strategies = switch (_strategyFilter) {
    '' => [_Strategy.normal],
    'all' => _Strategy.values,
    _ => [_Strategy.values.byName(_strategyFilter)],
  };
  if ((_iterationBudget ?? 1) <= 0) {
    throw ArgumentError.value(_iterationBudget, 'ITERATION_BUDGET');
  }
  for (final scenario in scenarios) {
    for (final seed in seeds) {
      for (final strategy in strategies) {
        final name = '${scenario.name} seed=$seed';
        test(_strategyFilter.isEmpty ? name : '$name strategy=${strategy.name}',
            () => _simulate(scenario, seed, strategy),
            timeout: const Timeout(Duration(minutes: 10)));
      }
    }
  }
}
