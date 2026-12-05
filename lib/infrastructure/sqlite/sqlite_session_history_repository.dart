import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/entities/session.dart';
import '../../domain/repository/session_repository/session_history_repository.dart';
import 'database_helper.dart';

class SqliteSessionHistoryRepository implements SessionHistoryRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  static const String _tableName = 'sessions';

  @override
  Future<List<Session>> getAll() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps =
        await db.query(_tableName, orderBy: 'id ASC');
    return maps.map((map) {
      return Session.fromJson(jsonDecode(map['content']));
    }).toList();
  }

  @override
  Future<void> add(Session session) async {
    final db = await _dbHelper.database;
    await db.insert(
      _tableName,
      {
        'id': session.index,
        'content': jsonEncode(session.toJson()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> update(Session session) async {
    final db = await _dbHelper.database;
    await db.update(
      _tableName,
      {
        'content': jsonEncode(session.toJson()),
      },
      where: 'id = ?',
      whereArgs: [session.index],
    );
  }

  @override
  Future<void> clear() async {
    final db = await _dbHelper.database;
    await db.delete(_tableName);
  }

  @override
  Future<void> replaceAll(List<Session> sessions) async {
    final db = await _dbHelper.database;
    await db.transaction((transaction) async {
      final batch = transaction.batch();
      batch.delete(_tableName);
      for (final session in sessions) {
        batch.insert(_tableName, {
          'id': session.index,
          'content': jsonEncode(session.toJson()),
        });
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> delete(int sessionIndex) async {
    final db = await _dbHelper.database;
    await db.delete(
      _tableName,
      where: 'id = ?',
      whereArgs: [sessionIndex],
    );
  }
}
