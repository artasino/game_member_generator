import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/repository/player_repository/player_repository.dart';
import 'package:game_member_generator/presentation/notifiers/player_notifier.dart';

class MockPlayerRepository implements PlayerRepository {
  final List<Player> _players;

  MockPlayerRepository(this._players);

  @override
  Future<List<Player>> getActive() async =>
      _players.where((p) => p.isActive).toList();

  @override
  Future<List<Player>> getAll() async => List<Player>.from(_players);

  @override
  Future<void> add(Player player) async => _players.add(player);

  @override
  Future<void> addAll(List<Player> players) async {
    for (final player in players) {
      await add(player);
    }
  }

  @override
  Future<void> remove(String id) async =>
      _players.removeWhere((p) => p.id == id);

  @override
  Future<void> removeAll(List<String> ids) async {
    final idSet = ids.toSet();
    _players.removeWhere((p) => idSet.contains(p.id));
  }

  @override
  Future<void> update(Player player) async {
    final index = _players.indexWhere((p) => p.id == player.id);
    if (index != -1) {
      _players[index] = player;
    }
  }

  @override
  Future<void> updateAll(List<Player> players) async {
    for (final player in players) {
      await update(player);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PlayerNotifier duplicate names', () {
    const existing =
        Player(id: '1', name: '佐藤', yomigana: 'さとう', gender: Gender.male);
    const sameName =
        Player(id: '2', name: '佐藤', yomigana: 'さとお', gender: Gender.male);
    const other =
        Player(id: '3', name: '鈴木', yomigana: 'すずき', gender: Gender.male);

    test('rejects the same name and gender regardless of ID or reading',
        () async {
      final repo = MockPlayerRepository([existing]);
      final notifier = PlayerNotifier(repo);
      addTearDown(notifier.dispose);

      await expectLater(
        notifier.addPlayer(sameName.copyWith(name: '　佐藤 ')),
        throwsA(isA<DuplicatePlayerNameException>().having(
          (error) => error.toString(),
          'message',
          '全く同じ名前があります。区別できる名前をつけてください',
        )),
      );
      expect(await repo.getAll(), [existing]);

      expect(await notifier.addPlayer(sameName.copyWith(gender: Gender.female)),
          isTrue);
    });

    test('rejects a duplicate rename and allows edits with the same ID',
        () async {
      final repo = MockPlayerRepository([existing, sameName, other]);
      final notifier = PlayerNotifier(repo);
      addTearDown(notifier.dispose);

      await expectLater(
        notifier.updatePlayer(other.copyWith(name: existing.name)),
        throwsA(isA<DuplicatePlayerNameException>()),
      );
      await notifier.updatePlayer(existing.copyWith(isMustRest: true));
      expect((await repo.getAll()).first.isMustRest, isTrue);
    });

    test('allows the same name across genders and validates gender changes',
        () async {
      final repo = MockPlayerRepository([existing]);
      final notifier = PlayerNotifier(repo);
      addTearDown(notifier.dispose);

      final female = sameName.copyWith(gender: Gender.female);
      expect(await notifier.addPlayersBulk([female]), (1, 0));
      await expectLater(
        notifier.updatePlayer(female.copyWith(gender: Gender.male)),
        throwsA(isA<DuplicatePlayerNameException>()),
      );
      expect(await repo.getAll(), [existing, female]);
    });

    test('rejects the whole batch if two new names are identical', () async {
      final repo = MockPlayerRepository([other]);
      final notifier = PlayerNotifier(repo);
      addTearDown(notifier.dispose);

      await expectLater(
        notifier.addPlayersBulk([existing, sameName]),
        throwsA(isA<DuplicatePlayerNameException>()),
      );
      expect(await repo.getAll(), [other]);
    });

    test('concurrent registrations of the same name save only one', () async {
      final repo = MockPlayerRepository([]);
      final notifier = PlayerNotifier(repo);
      addTearDown(notifier.dispose);

      final first = notifier.addPlayer(existing);
      final duplicate = expectLater(
        notifier.addPlayer(sameName),
        throwsA(isA<DuplicatePlayerNameException>()),
      );
      expect(await first, isTrue);
      await duplicate;
      expect(await repo.getAll(), [existing]);
    });

    test('clipboard import reports a duplicate and saves no rows', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        expect(call.method, 'Clipboard.getData');
        return {
          'text': jsonEncode([sameName.toJson(), other.toJson()])
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final repo = MockPlayerRepository([existing]);
      final notifier = PlayerNotifier(repo);
      addTearDown(notifier.dispose);

      expect(await notifier.importPlayersFromClipboard(),
          DuplicatePlayerNameException.message);
      expect(await repo.getAll(), [existing]);
    });
  });

  group('Player.copyWith', () {
    test('excludedPartnerId は未指定なら維持し、null 指定ならクリアできること', () {
      const player = Player(
        id: 'p1',
        name: 'P1',
        yomigana: 'p1',
        gender: Gender.male,
        excludedPartnerId: 'p2',
      );

      final unchanged = player.copyWith(name: 'P1 updated');
      final cleared = player.copyWith(excludedPartnerId: null);

      expect(unchanged.excludedPartnerId, 'p2');
      expect(cleared.excludedPartnerId, isNull);
    });
  });

  group('PlayerNotifier partner link/unlink', () {
    test('unlinkPartner で copyWith(excludedPartnerId: null) が保存後に反映されること',
        () async {
      final repo = MockPlayerRepository([
        const Player(
          id: 'a',
          name: 'A',
          yomigana: 'a',
          gender: Gender.male,
          excludedPartnerId: 'b',
        ),
        const Player(
          id: 'b',
          name: 'B',
          yomigana: 'b',
          gender: Gender.female,
          excludedPartnerId: 'a',
        ),
      ]);

      final notifier = PlayerNotifier(repo);
      await Future<void>.delayed(Duration.zero);

      await notifier.unlinkPartner('a');

      final updatedA = repo._players.firstWhere((p) => p.id == 'a');
      final updatedB = repo._players.firstWhere((p) => p.id == 'b');

      expect(updatedA.excludedPartnerId, isNull);
      expect(updatedB.excludedPartnerId, isNull);
      expect(
        notifier.players.firstWhere((p) => p.id == 'a').excludedPartnerId,
        isNull,
      );
    });

    test('linkPartner で既存ペア解除時の null 指定が保存後に反映されること', () async {
      final repo = MockPlayerRepository([
        const Player(
          id: 'a',
          name: 'A',
          yomigana: 'a',
          gender: Gender.male,
          excludedPartnerId: 'c',
        ),
        const Player(
          id: 'b',
          name: 'B',
          yomigana: 'b',
          gender: Gender.female,
          excludedPartnerId: 'd',
        ),
        const Player(
          id: 'c',
          name: 'C',
          yomigana: 'c',
          gender: Gender.female,
          excludedPartnerId: 'a',
        ),
        const Player(
          id: 'd',
          name: 'D',
          yomigana: 'd',
          gender: Gender.male,
          excludedPartnerId: 'b',
        ),
      ]);

      final notifier = PlayerNotifier(repo);
      await Future<void>.delayed(Duration.zero);

      await notifier.linkPartner('a', 'b');

      final updatedA = repo._players.firstWhere((p) => p.id == 'a');
      final updatedB = repo._players.firstWhere((p) => p.id == 'b');
      final updatedC = repo._players.firstWhere((p) => p.id == 'c');
      final updatedD = repo._players.firstWhere((p) => p.id == 'd');

      expect(updatedA.excludedPartnerId, 'b');
      expect(updatedB.excludedPartnerId, 'a');
      expect(updatedC.excludedPartnerId, isNull);
      expect(updatedD.excludedPartnerId, isNull);
      expect(
        notifier.players.firstWhere((p) => p.id == 'c').excludedPartnerId,
        isNull,
      );
      expect(
        notifier.players.firstWhere((p) => p.id == 'd').excludedPartnerId,
        isNull,
      );
    });
  });

  test('画像から読んだ参加表のとおりに参加を設定し、結びつけた名前を覚える', () async {
    final repo = MockPlayerRepository([
      const Player(id: 'a', name: '鈴木よな', yomigana: '', gender: Gender.male),
      const Player(
          id: 'b',
          name: '太郎',
          yomigana: '',
          gender: Gender.male,
          isActive: false),
      const Player(id: 'c', name: '大西', yomigana: '', gender: Gender.female),
    ]);
    final notifier = PlayerNotifier(repo);
    addTearDown(notifier.dispose);

    final count = await notifier.applyImageAttendance(
      attendingIds: {'a', 'b'},
      deactivateOthers: true,
      newAliases: {'a': '鈴木誉和'},
    );
    final players = {for (final p in await repo.getAll()) p.id: p};
    expect(count, 2);
    expect(players['a']!.aliases, ['鈴木誉和']);
    expect(players['b']!.isActive, isTrue);
    expect(players['c']!.isActive, isFalse);

    // 同じ名前は重ねて覚えない。参加表にない人を残すこともできる。
    await notifier.applyImageAttendance(
      attendingIds: {'a'},
      deactivateOthers: false,
      newAliases: {'a': '鈴木誉和'},
    );
    final again = {for (final p in await repo.getAll()) p.id: p};
    expect(again['a']!.aliases, ['鈴木誉和']);
    expect(again['b']!.isActive, isTrue);
  });
}
