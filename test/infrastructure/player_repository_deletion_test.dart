import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/repository/player_repository/player_repository.dart';
import 'package:game_member_generator/infrastructure/shared_preferences/shared_preferences_player_repository.dart';
import 'package:game_member_generator/infrastructure/sqlite/database_helper.dart';
import 'package:game_member_generator/infrastructure/sqlite/sqlite_player_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Player player(String id, [String? partnerId]) => Player(
      id: id,
      name: id,
      yomigana: '',
      gender: Gender.male,
      excludedPartnerId: partnerId,
    );

Future<void> verifyDeletion(PlayerRepository repository) async {
  await repository.addAll([
    player('a', 'b'),
    player('b', 'a'),
    player('c', 'a'),
    player('d', 'e'),
    player('e', 'd'),
    player('f', 'e'),
    player('g', 'h'),
    player('h', 'g'),
  ]);

  Future<Map<String, String?>> links() async => {
        for (final player in await repository.getAll())
          player.id: player.excludedPartnerId,
      };

  await repository.remove('a');
  expect(await links(), {
    'b': null,
    'c': null,
    'd': 'e',
    'e': 'd',
    'f': 'e',
    'g': 'h',
    'h': 'g',
  });

  await repository.removeAll(['b', 'e', 'e']);
  expect(await links(), {
    'c': null,
    'd': null,
    'f': null,
    'g': 'h',
    'h': 'g',
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Web player deletion clears incoming restrictions', () async {
    SharedPreferences.setMockInitialValues({});
    await verifyDeletion(SharedPreferencesPlayerRepository());
  });

  test('concurrent Web player deletions clear both sets of links', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = SharedPreferencesPlayerRepository();
    await repository.addAll([
      player('a', 'b'),
      player('b', 'a'),
      player('c', 'd'),
      player('d', 'c'),
    ]);

    await Future.wait([repository.remove('a'), repository.remove('c')]);

    expect({
      for (final p in await repository.getAll()) p.id: p.excludedPartnerId,
    }, {
      'b': null,
      'd': null
    });
  });

  test('SQLite player deletion clears incoming restrictions', () async {
    final directory = await Directory.systemTemp.createTemp('gmg-players-');
    addTearDown(() => directory.delete(recursive: true));
    DatabaseHelper.initFfi();
    await databaseFactory.setDatabasesPath(directory.path);
    final db = await DatabaseHelper().database;
    addTearDown(db.close);

    await verifyDeletion(SqlitePlayerRepository());
  });
}
