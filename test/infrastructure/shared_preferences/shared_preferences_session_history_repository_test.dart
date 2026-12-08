import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/infrastructure/shared_preferences/shared_preferences_session_history_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Repo = SharedPreferencesSessionHistoryRepository;

void main() {
  final players = List.generate(
    12,
    (i) => Player(
      id: 'p$i',
      name: '選手$i',
      yomigana: i == 0 ? 'せんしゅ' : '',
      gender: i.isEven ? Gender.male : Gender.female,
      isMustRest: i == 1,
      isEarlyDeparture: i == 2,
      isActive: i != 3,
      lateArrivalRound: i == 4 ? 3 : null,
      mixedPartnerId: i == 5 ? 'p6' : null,
    ),
  );
  Session session(int index) => Session(
        index,
        [
          Game(MatchType.mixedDoubles, Team(players[0], players[1]),
              Team(players[2], players[3])),
          Game(MatchType.fixedDoubles, Team(players[4], players[5]),
              Team(players[6], players[7])),
        ],
        restingPlayers: players.sublist(8),
        childcarePlayerIds: index == 2 ? {'p9'} : const {},
      );
  String json(Session s) => jsonEncode(s.toJson());

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('moves the single-key history to one key per match', () async {
    final legacy = [session(1), session(2)];
    SharedPreferences.setMockInitialValues({
      'gmg.sessions.v1': jsonEncode(legacy.map((s) => s.toJson()).toList()),
    });
    final repo = Repo();

    final loaded = await repo.getAll();
    expect(loaded.map(json), legacy.map(json));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('gmg.sessions.v1'), isNull);
    expect(prefs.getString(Repo.indexKey), '[1,2]');
    expect(prefs.getString(Repo.sessionKey(2)), isNotNull);
    // 2回目からは新しい形式から読む。
    expect((await Repo().getAll()).map(json), legacy.map(json));
  });

  test('also migrates the oldest key', () async {
    SharedPreferences.setMockInitialValues({
      'sessions': jsonEncode([session(1).toJson()]),
    });
    expect((await Repo().getAll()).single.index, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('sessions'), isNull);
  });

  test('restores every player field after compaction', () async {
    final repo = Repo();
    await repo.add(session(2));
    expect((await repo.getAll()).map(json), [json(session(2))]);
  });

  test('stores less text than the previous format', () async {
    final repo = Repo();
    await repo.add(session(1));
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(Repo.sessionKey(1))!;
    expect(stored.length, lessThan(json(session(1)).length * 0.7));
  });

  test('adding writes only that match and keeps the others', () async {
    final repo = Repo();
    await repo.add(session(1));
    final prefs = await SharedPreferences.getInstance();
    final first = prefs.getString(Repo.sessionKey(1));
    await repo.add(session(2));
    expect(prefs.getString(Repo.sessionKey(1)), first);
    expect((await repo.getAll()).map((s) => s.index), [1, 2]);

    final changed = session(2).copyWith(games: [session(2).games.last]);
    await repo.update(changed);
    expect((await repo.getAll()).last.games, hasLength(1));
    expect(prefs.getString(Repo.indexKey), '[1,2]');
  });

  test('delete, replaceAll and clear remove stale keys', () async {
    final repo = Repo();
    for (final i in [1, 2, 3]) {
      await repo.add(session(i));
    }
    final prefs = await SharedPreferences.getInstance();

    await repo.delete(2);
    expect((await repo.getAll()).map((s) => s.index), [1, 3]);
    expect(prefs.getString(Repo.sessionKey(2)), isNull);

    await repo.replaceAll([session(1)]);
    expect((await repo.getAll()).map((s) => s.index), [1]);
    expect(prefs.getString(Repo.sessionKey(3)), isNull);

    await repo.clear();
    expect(await repo.getAll(), isEmpty);
    expect(prefs.getKeys().where((k) => k.startsWith('gmg.sessions')), isEmpty);
  });

  test('reports a full browser storage in Japanese', () {
    expect(Repo.isQuotaError(Exception('QuotaExceededError: setItem')), isTrue);
    expect(Repo.isQuotaError(Exception('other')), isFalse);
    expect(const SessionStorageException(storageFull: true).toString(),
        contains('保存容量が足りない'));
    expect(const SessionStorageException().toString(), contains('保存できませんでした'));
  });
}
