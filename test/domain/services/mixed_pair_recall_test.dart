import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/player_stats.dart';
import 'package:game_member_generator/domain/entities/player_stats_pool.dart';
import 'package:game_member_generator/domain/entities/player_with_stats.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/match_making_service.dart';
import 'package:game_member_generator/domain/services/match_rotation_service.dart';
import 'package:game_member_generator/domain/services/rest_rotation_planner.dart';

const _mixed = MatchType.mixedDoubles;
const _playing = {'m1', 'm2', 'f1', 'f2'};

PlayerWithStats _member(
  String id,
  Gender gender, {
  String? partnerId,
  String? excludedPartnerId,
  int consecutiveRests = 0,
  int totalMatches = 0,
  bool isMustRest = false,
  bool isEarlyDeparture = false,
  bool isActive = true,
  bool firstArrivalRound = false,
  bool awaitingArrival = false,
}) =>
    PlayerWithStats(
      player: Player(
        id: id,
        name: id,
        yomigana: '',
        gender: gender,
        mixedPartnerId: partnerId,
        excludedPartnerId: excludedPartnerId,
        isActive: isActive,
        isMustRest: isMustRest,
        isEarlyDeparture: isEarlyDeparture,
      ),
      stats: PlayerStats(
        totalMatches: totalMatches,
        totalRests: 0,
        typeCounts: {},
        partnerCounts: {},
        opponentCounts: {},
        consecutiveRests: consecutiveRests,
        firstArrivalRound: firstArrivalRound,
        awaitingArrival: awaitingArrival,
      ),
    );

List<PlayerWithStats> _players({
  PlayerWithStats? partner,
  List<PlayerWithStats>? playingWomen,
  String? excludedPartnerId,
}) =>
    [
      _member(
        'm1',
        Gender.male,
        partnerId: 'f3',
        excludedPartnerId: excludedPartnerId,
      ),
      _member('m2', Gender.male),
      ...playingWomen ??
          [_member('f1', Gender.female), _member('f2', Gender.female)],
      partner ?? _member('f3', Gender.female, partnerId: 'm1'),
    ];

({RotationSelection selection, Set<String> requiredMixedIds})? _plan(
  List<PlayerWithStats> players, {
  Set<String> forcedRestIds = const {},
  Set<String> pairedMixedIds = const {},
  Set<String> mixedIds = _playing,
}) =>
    RestRotationPlanner().planMixedPairRecall(
      matchTypes: [if (mixedIds.isNotEmpty) _mixed else MatchType.fixedDoubles],
      pool: PlayerStatsPool(players),
      playingIds: _playing,
      mixedIds: mixedIds,
      pairedMixedIds: pairedMixedIds,
      forcedRestIds: forcedRestIds,
    );

void main() {
  test('休みと出場回数の評価が同じなら、混合の固定ペアを呼び寄せる', () {
    final result = _plan(_players())!;
    expect(result.requiredMixedIds, {'m1', 'f3'});
    expect(result.selection.playerIds, {'m1', 'm2', 'f2', 'f3'});
  });

  test('混合の固定ペアを呼び寄せるために、既に組んだ固定ペアを外さない', () {
    final result = _plan(
      [
        _member('m1', Gender.male, partnerId: 'f3'),
        _member('m2', Gender.male, partnerId: 'f1'),
        _member('f1', Gender.female, partnerId: 'm2'),
        _member('f2', Gender.female),
        _member('f3', Gender.female, partnerId: 'm1'),
      ],
      pairedMixedIds: {'m2', 'f1'},
    )!;
    expect(result.requiredMixedIds, {'m1', 'm2', 'f1', 'f3'});
    expect(result.selection.playerIds, {'m1', 'm2', 'f1', 'f3'});
  });

  test('複数の呼び寄せが競合しても、混合の枠内でだけ入れ替える', () {
    final result = _plan([
      _member('m1', Gender.male, partnerId: 'f3'),
      _member('m2', Gender.male, partnerId: 'f4'),
      _member('f1', Gender.female, partnerId: 'm3'),
      _member('f2', Gender.female, partnerId: 'm4'),
      _member('f3', Gender.female, partnerId: 'm1'),
      _member('f4', Gender.female, partnerId: 'm2'),
      _member('m3', Gender.male, partnerId: 'f1'),
      _member('m4', Gender.male, partnerId: 'f2'),
    ])!;

    expect(result.requiredMixedIds, {'m1', 'm2', 'f3', 'f4'});
    expect(result.selection.playerIds, result.requiredMixedIds);
  });

  test('育児担当や相互に指定されていない相手を呼び寄せない', () {
    expect(_plan(_players(), forcedRestIds: {'f3'}), isNull);
    expect(_plan(_players(partner: _member('f3', Gender.female))), isNull);
    expect(_plan(_players(), mixedIds: {}), isNull);
  });

  test('一時休み・早退・遅刻中・不参加の相手を呼び寄せない', () {
    for (final partner in [
      _member('f3', Gender.female, partnerId: 'm1', isMustRest: true),
      _member('f3', Gender.female, partnerId: 'm1', isEarlyDeparture: true),
      _member('f3', Gender.female, partnerId: 'm1', awaitingArrival: true),
      _member('f3', Gender.female, partnerId: 'm1', isActive: false),
    ]) {
      expect(_plan(_players(partner: partner)), isNull);
    }
  });

  test('呼び寄せによる同時出場制限の違反を避ける', () {
    expect(_plan(_players(excludedPartnerId: 'f3')), isNull);
    expect(
      _plan(_players(
        partner: _member(
          'f3',
          Gender.female,
          partnerId: 'm1',
          excludedPartnerId: 'm2',
        ),
      )),
      isNull,
    );
  });

  test('同時出場制限で休んでいる相手を、今出ている側と入れ替えない', () {
    expect(
      _plan(_players(
        partner: _member(
          'f3',
          Gender.female,
          partnerId: 'm1',
          excludedPartnerId: 'f1',
        ),
        playingWomen: [
          _member('f1', Gender.female, excludedPartnerId: 'f3'),
          _member('f2', Gender.female),
        ],
      )),
      isNull,
    );
  });

  test('呼び寄せによる連続休みや出場回数の偏りを避ける', () {
    expect(
      _plan(_players(playingWomen: [
        _member('f1', Gender.female, consecutiveRests: 1),
        _member('f2', Gender.female, consecutiveRests: 1),
      ])),
      isNull,
    );
    expect(
      _plan(_players(
        partner: _member('f3', Gender.female, partnerId: 'm1', totalMatches: 1),
      )),
      isNull,
    );
  });

  test('呼び寄せによって到着直後の優先出場を減らさない', () {
    expect(
      _plan(_players(playingWomen: [
        _member('f1', Gender.female, firstArrivalRound: true),
        _member('f2', Gender.female, firstArrivalRound: true),
      ])),
      isNull,
    );
  });

  test('呼び寄せによる次の試合の連続休みを避ける', () {
    expect(
      _plan([
        ..._players(playingWomen: [
          _member('f1', Gender.female, excludedPartnerId: 'm3'),
          _member('f2', Gender.female, excludedPartnerId: 'm4'),
        ]),
        _member('m3', Gender.male, excludedPartnerId: 'f1'),
        _member('m4', Gender.male, excludedPartnerId: 'f2'),
      ]),
      isNull,
    );
  });

  test('出場者を選び直す必要がない試合でも、呼び寄せを実際の試合に反映する', () async {
    final pool = PlayerStatsPool(_players());
    final calls = <Set<String>?>[];
    final service = MatchRotationService(({
      required matchTypes,
      required playerStats,
      selectedPlayerIds,
    }) async {
      calls.add(selectedPlayerIds);
      final ids = selectedPlayerIds ?? _playing;
      final women = playerStats.females.all
          .where((p) => ids.contains(p.id))
          .map((p) => p.player)
          .toList();
      return MatchGenerationResult(
        games: [
          Game(
            _mixed,
            Team(playerStats.getPlayer('m1').player, women[0]),
            Team(playerStats.getPlayer('m2').player, women[1]),
          ),
        ],
        restingPlayers: playerStats.all
            .where((p) => !ids.contains(p.id))
            .map((p) => p.player)
            .toList(),
      );
    });

    final result = await service.plan(
      matchTypes: [_mixed],
      playerStats: pool,
    );
    expect(calls, [
      null,
      {'m1', 'm2', 'f2', 'f3'}
    ]);
    final game = result.normal.games.single;
    expect(
      [game.teamA, game.teamB].any(
        (team) => team.containsPlayer('m1') && team.containsPlayer('f3'),
      ),
      isTrue,
    );
    expect(result.normal.restingPlayers.map((p) => p.id), ['f1']);
    expect(result.alternative, isNull);
  });

  test('keeps the normal round when a recall uses an unselected player',
      () async {
    final pool = PlayerStatsPool(_players());
    final service = MatchRotationService(({
      required matchTypes,
      required playerStats,
      selectedPlayerIds,
    }) async {
      Player player(String id) => playerStats.getPlayer(id).player;
      final recalling = selectedPlayerIds?.contains('f3') ?? false;
      return MatchGenerationResult(
        games: [
          Game(
            _mixed,
            Team(player('m1'), player(recalling ? 'f3' : 'f1')),
            Team(player('m2'), player(recalling ? 'f1' : 'f2')),
          ),
        ],
        restingPlayers: [player(recalling ? 'f2' : 'f3')],
      );
    });

    final result = await service.plan(
      matchTypes: [_mixed],
      playerStats: pool,
    );

    expect(result.normal.games.single.teamA.player2.id, 'f1');
    expect(result.normal.restingPlayers.single.id, 'f3');
  });
}
