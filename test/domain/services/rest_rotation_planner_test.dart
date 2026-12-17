import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/auto_match_type_service.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';
import 'package:game_member_generator/domain/services/rest_rotation_planner.dart';

Set<String> ids(int start, int count) => {
      for (var index = start; index < start + count; index++) 'p$index',
    };

PlayerStatsPool pool(
  int count,
  List<Set<String>> history,
  Map<String, int> streaks,
) {
  return PlayerStatsPool(
    [
      for (final id in ids(0, count))
        PlayerWithStats(
          player: Player(id: id, name: id, yomigana: '', gender: Gender.male),
          stats: PlayerStats(
            totalMatches: history.where((round) => round.contains(id)).length,
            totalRests: 0,
            typeCounts: {},
            partnerCounts: {},
            opponentCounts: {},
            consecutiveRests: streaks[id] ?? 0,
          ),
        ),
    ],
    previousMaleSelections: history,
    previousFemaleSelections: [for (final _ in history) <String>{}],
  );
}

void main() {
  final planner = RestRotationPlanner();

  test('同じ条件の別案なら、過去の追加休みが少ない人に分散する', () {
    final first = ids(0, 4);
    final second = ids(4, 4);
    final players = pool(8, [first, second], {for (final id in first) id: 1});
    for (final target in first) {
      final result = planner.plan(
        matchTypes: [MatchType.maleDoubles],
        pool: players,
        baselineIds: first,
        previousExtraRests: {for (final id in first) id: id == target ? 1 : 2},
      );
      expect(result.normal, isNull);
      expect(first.difference(result.exception!.playerIds), {target});
    }
  });

  for (final courts in [1, 3]) {
    test('${courts * 8} players mix the rotation with one second rest', () {
      final slots = courts * 4;
      final first = ids(0, slots);
      final second = ids(slots, slots);
      final result = planner.plan(
        matchTypes: List.filled(courts, MatchType.maleDoubles),
        pool: pool(slots * 2, [first, second], {for (final id in first) id: 1}),
        baselineIds: first,
      );

      expect(result.normal, isNull);
      final alternative = result.exception!;
      expect(alternative.longestRest, 2);
      expect(alternative.consecutiveRestCount, 1);
      expect(alternative.playerIds.intersection(first), hasLength(slots - 1));
      expect(alternative.playerIds.intersection(second), hasLength(1));
    });
  }

  test('three courts with 14 men and 12 women break the repeated female group',
      () {
    final maleIds = ids(0, 14);
    final femaleIds = ids(14, 12);
    final maleLastRound = ids(0, 4);
    final baselineMales = ids(4, 8);
    final repeatedFemales = ids(14, 4);
    final femaleLastRound = femaleIds.difference(repeatedFemales);
    final previousMaleGroups = [ids(6, 8), maleLastRound];
    final previousFemaleGroups = [repeatedFemales, femaleLastRound];
    final stats = pool(
      26,
      [
        {...previousMaleGroups.first, ...repeatedFemales},
        {...maleLastRound, ...femaleLastRound},
      ],
      {
        for (final id in maleIds.difference(maleLastRound)) id: 1,
        for (final id in repeatedFemales) id: 1,
      },
    );
    final mixedPool = PlayerStatsPool(
      [
        for (final player in stats.all)
          if (femaleIds.contains(player.id))
            PlayerWithStats(
              player: player.player.copyWith(gender: Gender.female),
              stats: player.stats,
            )
          else
            player,
      ],
      previousMaleSelections: previousMaleGroups,
      previousFemaleSelections: previousFemaleGroups,
    );

    final result = planner.plan(
      matchTypes: [
        MatchType.maleDoubles,
        MatchType.maleDoubles,
        MatchType.femaleDoubles,
      ],
      pool: mixedPool,
      baselineIds: {...baselineMales, ...repeatedFemales},
      fixedMaleCount: 8,
      compareGendersSeparately: true,
    );

    final normalIds =
        result.normal?.playerIds ?? {...baselineMales, ...repeatedFemales};
    expect(normalIds.intersection(femaleIds), repeatedFemales);
    final alternative = result.exception!;
    expect(alternative.playerIds.intersection(maleIds), hasLength(8));
    expect(alternative.playerIds.intersection(repeatedFemales), hasLength(3));
    expect(alternative.consecutiveRestCount, 3);
    expect(alternative.longestRest, 2);
  });

  test('13 men and 12 women: the alternative breaks the 8/4 cycle', () {
    final players = [
      for (var i = 0; i < 25; i++)
        Player(
          id: 'p$i',
          name: '選手$i',
          yomigana: '',
          gender: i < 13 ? Gender.male : Gender.female,
        ),
    ];
    final women = players.skip(13).map((player) => player.id).toSet();
    final history = <Session>[];
    final normalWomen = <Set<String>>[];
    Set<String>? changedWomen;
    final calculator = PlayerStatsCalculator();

    for (var round = 0; round < 4; round++) {
      final stats =
          calculator.buildPool(allPlayers: players, sessions: history);
      final recommendation = const AutoMatchTypeService().recommend(
        stats,
        3,
        AutoCourtPolicy.genderSeparated,
      )!;
      final result = planner.plan(
        matchTypes: recommendation.matchTypes,
        pool: stats,
        baselineIds: recommendation.playerIds,
        fixedMaleCount: recommendation.matchTypes
                .where((type) => type == MatchType.maleDoubles)
                .length *
            4,
        compareGendersSeparately: true,
      );
      final normal = result.normal?.playerIds ?? recommendation.playerIds;
      final selectedWomen = normal.intersection(women);
      normalWomen.add(selectedWomen);

      expect(recommendation.matchTypes, hasLength(3));
      expect(
          recommendation.matchTypes,
          everyElement(
            isIn([MatchType.maleDoubles, MatchType.femaleDoubles]),
          ));
      if (round > 0) {
        expect(normalWomen[round - 1].intersection(selectedWomen), isEmpty,
            reason: '通常案では女子の連続休みを避ける');
      }
      if (round >= 2) {
        expect(selectedWomen, normalWomen[round - 2]);
      }

      if (round == 2) {
        final alternative = result.exception!;
        changedWomen = alternative.playerIds.intersection(women);
        expect(changedWomen, hasLength(selectedWomen.length));
        expect(changedWomen, isNot(equals(selectedWomen)));
        expect(alternative.playerIds, hasLength(12));
        expect(alternative.longestRest, 2);
        expect(women.difference(normalWomen[round - 1].union(changedWomen)),
            hasLength(1));
      }

      final chosen = players.where((player) => normal.contains(player.id));
      final menOnCourt =
          chosen.where((player) => player.gender == Gender.male).iterator;
      final womenOnCourt =
          chosen.where((player) => player.gender == Gender.female).iterator;
      final games = recommendation.matchTypes.map((type) {
        final iterator =
            type == MatchType.maleDoubles ? menOnCourt : womenOnCourt;
        final four = List.generate(4, (_) {
          expect(iterator.moveNext(), isTrue);
          return iterator.current;
        });
        return Game(type, Team(four[0], four[1]), Team(four[2], four[3]));
      }).toList();
      history.add(Session(
        round + 1,
        games,
        restingPlayers:
            players.where((player) => !normal.contains(player.id)).toList(),
      ));
    }

    final sizes = normalWomen.map((group) => group.length).toList();
    expect(sizes, anyOf(equals([8, 4, 8, 4]), equals([4, 8, 4, 8])));
    expect(changedWomen, isNotNull);
  });

  test('mixed doubles also detect a repeated group of one gender', () {
    final stats = pool(8, [], {'p0': 1, 'p1': 1, 'p4': 1, 'p5': 1});
    final mixedPool = PlayerStatsPool(
      [
        for (final player in stats.all)
          PlayerWithStats(
            player: player.player.copyWith(
              gender:
                  ids(4, 4).contains(player.id) ? Gender.female : Gender.male,
            ),
            stats: player.stats,
          ),
      ],
      previousMaleSelections: [
        {'p0', 'p2'},
        {'p2', 'p3'}
      ],
      previousFemaleSelections: [
        {'p4', 'p5'},
        {'p6', 'p7'}
      ],
    );
    final result = planner.plan(
      matchTypes: [MatchType.mixedDoubles],
      pool: mixedPool,
      baselineIds: {'p0', 'p1', 'p4', 'p5'},
      fixedMaleCount: 2,
      compareGendersSeparately: true,
    );
    final alternative = result.exception!;
    expect(alternative.playerIds.intersection({'p0', 'p1'}), hasLength(2));
    expect(alternative.playerIds.intersection({'p4', 'p5'}), hasLength(1));
    expect(alternative.consecutiveRestCount, 1);
  });

  test('regular rotation can offer an alternative with childcare fixed', () {
    final first = ids(0, 4);
    final second = ids(4, 4);
    const caregiver = 'p8';
    final result = planner.plan(
      matchTypes: [MatchType.maleDoubles],
      pool: pool(9, [
        first,
        {...ids(0, 3), caregiver},
        second
      ], {
        for (final id in first) id: 1
      }),
      baselineIds: first,
      fixedMaleCount: 4,
      forcedRestIds: {caregiver},
    );

    expect(result.normal, isNull);
    expect(result.exception!.playerIds, isNot(contains(caregiver)));
    expect(result.exception!.playerIds.intersection(first), hasLength(3));
    expect(result.exception!.longestRest, 2);
  });

  test('a three-group rotation can require a third consecutive rest', () {
    final first = ids(0, 4);
    final second = ids(4, 4);
    final third = ids(8, 4);
    final result = planner.plan(
      matchTypes: [MatchType.maleDoubles],
      pool: pool(
        12,
        [first, second, third],
        {for (final id in first) id: 2, for (final id in second) id: 1},
      ),
      baselineIds: first,
    );

    expect(result.normal, isNull);
    expect(result.exception?.longestRest, 3);
    expect(result.exception?.playerIds.intersection(first), hasLength(3));
  });

  test('detects a repeated group when two courts alternate with one', () {
    final first = ids(0, 8);
    final second = ids(8, 4);
    final result = planner.plan(
      matchTypes: List.filled(2, MatchType.maleDoubles),
      pool: pool(12, [first, second], {for (final id in first) id: 1}),
      baselineIds: first,
    );

    expect(result.normal, isNull);
    expect(result.exception?.longestRest, 2);
    expect(result.exception?.consecutiveRestCount, 1);
    expect(result.exception?.playerIds.intersection(second), hasLength(1));
  });

  test('an unseen group with the same rest profile needs no confirmation', () {
    final first = ids(0, 4);
    final second = ids(4, 3);
    final result = planner.plan(
      matchTypes: [MatchType.maleDoubles],
      pool: pool(
        7,
        [
          first,
          {...second, 'p0'},
        ],
        {
          for (final id in ['p1', 'p2', 'p3']) id: 1,
        },
      ),
      baselineIds: first,
    );

    expect(result.exception, isNull);
    expect(result.normal?.playerIds, containsAll(['p1', 'p2', 'p3']));
    expect(result.normal?.longestRest, 1);
  });
}
