import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/auto_court_assignment_preview.dart';
import 'package:game_member_generator/domain/services/auto_match_type_service.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';

void main() {
  final players = [
    for (final gender in Gender.values)
      for (var i = 0; i < 4; i++)
        Player(
          id: '${gender.name}$i',
          name: '${gender.name}$i',
          yomigana: '${gender.name}$i',
          gender: gender,
        ),
  ];
  final men = players.where((p) => p.gender == Gender.male).toList();
  final women = players.where((p) => p.gender == Gender.female).toList();
  final history = [
    Session(1, [
      Game(MatchType.maleDoubles, Team(men[0], men[1]), Team(men[2], men[3])),
      Game(MatchType.femaleDoubles, Team(women[0], women[1]),
          Team(women[2], women[3])),
    ]),
  ];
  final pool = PlayerStatsCalculator().buildPool(
    allPlayers: players,
    sessions: history,
  );

  test('assignment comparison runs only for equally ranked formats', () {
    var comparisons = 0;
    final separated = const AutoMatchTypeService().recommend(
      pool,
      1,
      AutoCourtPolicy.genderSeparated,
      compareAssignments: (candidate, incumbent) {
        comparisons++;
        expect(candidate.matchTypes, [MatchType.maleDoubles]);
        expect(incumbent.matchTypes, [MatchType.femaleDoubles]);
        return -1;
      },
    );
    expect(comparisons, 1);
    expect(separated?.matchTypes, [MatchType.maleDoubles]);

    final mixed = const AutoMatchTypeService().recommend(
      pool,
      1,
      AutoCourtPolicy.mix,
      compareAssignments: (_, __) => fail('Policy priority must come first'),
    );
    expect(mixed?.matchTypes, [MatchType.mixedDoubles]);
  });

  test('preview favors the less repeated court in an attendance tie', () {
    final pastPartners = List.generate(
      4,
      (i) => Player(
        id: 'past$i',
        name: 'past$i',
        yomigana: 'past$i',
        gender: Gender.female,
        isActive: false,
      ),
    );
    final diverseHistory = [
      Session(1, [
        for (var i = 0; i < 4; i += 2)
          Game(MatchType.mixedDoubles, Team(men[i], pastPartners[i]),
              Team(men[i + 1], pastPartners[i + 1])),
        history.single.games.last,
      ]),
    ];
    final diversePool = PlayerStatsCalculator().buildPool(
      allPlayers: [...players, ...pastPartners],
      sessions: diverseHistory,
    );
    expect(
      const AutoMatchTypeService()
          .recommend(diversePool, 1, AutoCourtPolicy.genderSeparated)
          ?.matchTypes,
      [MatchType.femaleDoubles],
    );
    final preview = AutoCourtAssignmentPreview();
    for (var i = 0; i < 2; i++) {
      expect(
        preview.recommend(
          diversePool,
          diverseHistory,
          1,
          AutoCourtPolicy.genderSeparated,
          forcedRestIds: {},
          specifiedRestIds: {},
        )?.matchTypes,
        [MatchType.maleDoubles],
      );
    }
  });

  test('preview keeps forced rests and follows the requested court policy', () {
    final recommendation = AutoCourtAssignmentPreview().recommend(
      pool,
      history,
      1,
      AutoCourtPolicy.genderSeparated,
      forcedRestIds: {women.first.id},
      specifiedRestIds: {women.first.id},
    )!;
    expect(recommendation.matchTypes, [MatchType.maleDoubles]);
    expect(recommendation.playerIds, men.map((p) => p.id).toSet());
    expect(recommendation.forcedRestIds, {women.first.id});
  });
}
