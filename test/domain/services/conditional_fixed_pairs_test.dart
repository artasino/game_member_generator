import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/algorithm/game_evaluator.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/entities/team.dart';

PlayerWithStats member(
  String id, {
  Gender gender = Gender.male,
  String? same,
  String? mixed,
}) =>
    PlayerWithStats(
      player: Player(
        id: id,
        name: id,
        yomigana: id,
        gender: gender,
        sameGenderPartnerId: same,
        mixedPartnerId: mixed,
      ),
      stats: PlayerStats(
        totalMatches: 0,
        totalRests: 0,
        typeCounts: {},
        opponentCounts: {},
        partnerCounts: {'a': 50, 'b': 50, 'x': 50},
        recentPartnerWeights: {'a': 50, 'b': 50, 'x': 50},
      ),
    );

Set<String> ids(Team team) => {team.player1.id, team.player2.id};

void main() {
  final evaluator = GameEvaluator();
  final a = member('a', same: 'b', mixed: 'x');
  final b = member('b', same: 'a');
  final x = member('x', gender: Gender.female, mixed: 'a');
  final y = member('y', gender: Gender.female);
  final others = List.generate(6, (i) => member('m$i'));

  test('same-gender partners assigned to separate courts are regrouped', () {
    final players = [a, ...others.take(3), b, ...others.skip(3)];
    final result = evaluator.evaluateSession(
      matchTypes: [MatchType.maleDoubles, MatchType.maleDoubles],
      selectedMales: players,
      benchMales: [],
      selectedFemales: [],
      benchFemales: [],
    );
    final teams = [
      for (final game in result.games)
        for (final team in [game.teamA, game.teamB]) ids(team),
    ];
    expect(teams.expand((team) => team),
        unorderedEquals(players.map((p) => p.id)));
    expect(teams, contains(unorderedEquals(['a', 'b'])));
  });

  test('only the fixed partner for the assigned format is enforced', () {
    final selected = [b, ...others.take(3), a, others[3], x, y];
    final result = evaluator.evaluateSession(
      matchTypes: [MatchType.maleDoubles, MatchType.mixedDoubles],
      selectedMales: selected.take(6).toList(),
      benchMales: [],
      selectedFemales: [x, y],
      benchFemales: [],
    );
    final game = result.games.last;
    final refined = evaluator.preferRecentPartnerVariety(
      game,
      {for (final player in selected) player.id: player},
    );
    expect([ids(refined.teamA), ids(refined.teamB)],
        contains(unorderedEquals(['a', 'x'])));
    expect(
        [ids(result.games.first.teamA), ids(result.games.first.teamB)]
            .expand((team) => team),
        contains('b'));
  });

  test('a resting fixed partner does not prevent selection', () {
    final result = evaluator.evaluateSession(
      matchTypes: [MatchType.maleDoubles],
      selectedMales: [a, ...others.take(3)],
      benchMales: [b],
      selectedFemales: [],
      benchFemales: [],
    );
    expect(
      [ids(result.games.single.teamA), ids(result.games.single.teamB)]
          .expand((team) => team),
      unorderedEquals(['a', 'm0', 'm1', 'm2']),
    );
  });

  test('mixed partners originally assigned to different courts are regrouped',
      () {
    final result = evaluator.evaluateSession(
      matchTypes: [MatchType.mixedDoubles, MatchType.mixedDoubles],
      selectedMales: [a, ...others.take(3)],
      benchMales: [],
      selectedFemales: [
        y,
        member('z', gender: Gender.female),
        x,
        member('w', gender: Gender.female),
      ],
      benchFemales: [],
    );
    expect(
      [
        for (final game in result.games) ...[ids(game.teamA), ids(game.teamB)]
      ],
      contains(unorderedEquals(['a', 'x'])),
    );
  });
  final women = List.generate(6, (i) => member('w$i', gender: Gender.female));

  for (final (otherType, men, women) in [
    (MatchType.maleDoubles, [a, ...others.take(5)], [x, y]),
    (MatchType.femaleDoubles, [a, others.first], [x, ...women.take(5)]),
    (
      MatchType.fixedDoubles,
      [others[0], others[1], a, others[2]],
      [
        x,
        y,
        ...women.take(2),
      ]
    ),
  ]) {
    test('selected mixed partner joins from ${otherType.displayName}', () {
      final types = otherType == MatchType.fixedDoubles
          ? [MatchType.mixedDoubles, otherType]
          : [otherType, MatchType.mixedDoubles];
      final result = evaluator.evaluateSession(
        matchTypes: types,
        selectedMales: men,
        benchMales: [],
        selectedFemales: women,
        benchFemales: [],
      );
      expect(result.games.map((game) => game.type), orderedEquals(types));
      final mixed = result.games.singleWhere(
        (game) => game.type == MatchType.mixedDoubles,
      );
      expect([ids(mixed.teamA), ids(mixed.teamB)],
          contains(unorderedEquals(['a', 'x'])));
      expect(
        result.games.expand((game) => [...ids(game.teamA), ...ids(game.teamB)]),
        unorderedEquals([...men, ...women].map((player) => player.id)),
      );
    });
  }

  test('mixed capacity preserves an existing pair and resolves split pairs',
      () {
    final completeMan = member('complete-m', mixed: 'complete-f');
    final completeWoman =
        member('complete-f', gender: Gender.female, mixed: 'complete-m');
    final splitMan = member('split-m', mixed: 'split-f');
    final splitWoman =
        member('split-f', gender: Gender.female, mixed: 'split-m');
    final men = [completeMan, a, splitMan, ...others.take(3)];
    final ladies = [completeWoman, splitWoman, x, ...women.take(3)];
    final result = evaluator.evaluateSession(
      matchTypes: [
        MatchType.mixedDoubles,
        MatchType.maleDoubles,
        MatchType.femaleDoubles,
      ],
      selectedMales: men,
      benchMales: [],
      selectedFemales: ladies,
      benchFemales: [],
    );

    final mixed = result.games.first;
    expect(
        [ids(mixed.teamA), ids(mixed.teamB)],
        unorderedEquals([
          unorderedEquals(['complete-m', 'complete-f']),
          unorderedEquals(['a', 'x']),
        ]));
    expect(
      result.games.expand((game) => [...ids(game.teamA), ...ids(game.teamB)]),
      unorderedEquals([...men, ...ladies].map((player) => player.id)),
    );
  });

  test('preferred selected pair can displace a pair after roster selection',
      () {
    final men = [
      a,
      b,
      ...others.take(2),
      member('c', mixed: 'u'),
      member('d', mixed: 'v'),
    ];
    final ladies = [
      x,
      ...women.take(3),
      member('u', gender: Gender.female, mixed: 'c'),
      member('v', gender: Gender.female, mixed: 'd'),
    ];
    final result = evaluator.evaluateSession(
      matchTypes: [
        MatchType.maleDoubles,
        MatchType.femaleDoubles,
        MatchType.mixedDoubles,
      ],
      selectedMales: men,
      benchMales: [],
      selectedFemales: ladies,
      benchFemales: [],
    );
    List<Set<String>> teams(Game game) => [ids(game.teamA), ids(game.teamB)];

    expect(teams(result.games[0]), contains(unorderedEquals(['a', 'b'])));
    expect(
        teams(result.games[2]),
        unorderedEquals([
          unorderedEquals(['c', 'u']),
          unorderedEquals(['d', 'v']),
        ]));
    final pool = PlayerStatsPool([...men, ...ladies]);
    final repaired =
        evaluator.prioritizeMixedPairs(result.games, {'a', 'x'}, pool);

    expect(teams(repaired[2]), contains(unorderedEquals(['a', 'x'])));
    expect(
      repaired.expand(teams).expand((team) => team),
      unorderedEquals([...men, ...ladies].map((player) => player.id)),
    );
    expect(evaluator.prioritizeMixedPairs(repaired, {'a', 'x'}, pool),
        same(repaired));
  });
}
