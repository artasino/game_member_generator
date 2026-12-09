import 'dart:convert';

import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/repository/session_repository/session_history_repository.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

/// 試合履歴を SharedPreferences（Web版では localStorage）に保存する。
///
/// 試合ごとに別のキーへ保存し、試合を追加・変更したときは、その試合と
/// 試合番号の一覧だけを書き込む。以前は全履歴を1つのキーにまとめて毎回
/// 書き直していたため、そのキーから読み込んだときに新しい形式へ移す。
class SharedPreferencesSessionHistoryRepository
    implements SessionHistoryRepository {
  /// 保存されている試合番号の一覧。
  static const String indexKey = 'gmg.sessions.v2.index';

  /// 試合ごとのキーの接頭辞（後ろに試合番号を付ける）。
  static const String sessionKeyPrefix = 'gmg.sessions.v2.';

  /// 以前の形式（全履歴を1つの JSON にしたもの）のキー。
  static const List<String> legacyKeys = ['gmg.sessions.v1', 'sessions'];

  static String sessionKey(int index) => '$sessionKeyPrefix$index';

  Future<SharedPreferences> get _prefs async => SharedPreferences.getInstance();

  @override
  Future<List<Session>> getAll() async {
    final prefs = await _prefs;
    final indexes = await _readIndexes(prefs);
    final sessions = <Session>[];
    for (final index in indexes) {
      final json = prefs.getString(sessionKey(index));
      if (json == null || json.isEmpty) continue;
      sessions.add(Session.fromJson(jsonDecode(json) as Map<String, dynamic>));
    }
    sessions.sort((a, b) => a.index.compareTo(b.index));
    return sessions;
  }

  @override
  Future<void> add(Session session) async {
    final prefs = await _prefs;
    final indexes = await _readIndexes(prefs);
    await _write(prefs, sessionKey(session.index), _encode(session));
    if (!indexes.contains(session.index)) {
      await _writeIndexes(prefs, [...indexes, session.index]);
    }
  }

  @override
  Future<void> update(Session session) => add(session);

  @override
  Future<void> delete(int sessionIndex) async {
    final prefs = await _prefs;
    final indexes = await _readIndexes(prefs);
    await _writeIndexes(
        prefs, indexes.where((index) => index != sessionIndex).toList());
    await prefs.remove(sessionKey(sessionIndex));
  }

  @override
  Future<void> clear() async {
    final prefs = await _prefs;
    for (final index in await _readIndexes(prefs)) {
      await prefs.remove(sessionKey(index));
    }
    await prefs.remove(indexKey);
    for (final key in legacyKeys) {
      await prefs.remove(key);
    }
  }

  @override
  Future<void> replaceAll(List<Session> sessions) async {
    final prefs = await _prefs;
    final previous = await _readIndexes(prefs);
    final next = sessions.map((s) => s.index).toSet();
    for (final session in sessions) {
      await _write(prefs, sessionKey(session.index), _encode(session));
    }
    await _writeIndexes(prefs, next.toList());
    for (final index in previous) {
      if (!next.contains(index)) await prefs.remove(sessionKey(index));
    }
  }

  Future<List<int>> _readIndexes(SharedPreferences prefs) async {
    final json = prefs.getString(indexKey);
    if (json != null) {
      return (jsonDecode(json) as List).cast<int>();
    }
    return _migrateLegacy(prefs);
  }

  /// 以前の形式の履歴を、試合ごとのキーに移す。
  Future<List<int>> _migrateLegacy(SharedPreferences prefs) async {
    for (final key in legacyKeys) {
      final json = prefs.getString(key);
      if (json == null || json.isEmpty) continue;
      final sessions = (jsonDecode(json) as List)
          .map((item) => Session.fromJson(item as Map<String, dynamic>))
          .toList();
      for (final session in sessions) {
        await _write(prefs, sessionKey(session.index), _encode(session));
      }
      final indexes = sessions.map((s) => s.index).toList();
      await _writeIndexes(prefs, indexes);
      // 移し終えてから以前のキーを消す。途中で失敗しても以前の履歴は残る。
      for (final legacy in legacyKeys) {
        await prefs.remove(legacy);
      }
      return indexes;
    }
    return const [];
  }

  Future<void> _writeIndexes(SharedPreferences prefs, List<int> indexes) =>
      _write(prefs, indexKey, jsonEncode(indexes.toSet().toList()..sort()));

  Future<void> _write(
    SharedPreferences prefs,
    String key,
    String value,
  ) async {
    bool saved;
    try {
      saved = await prefs.setString(key, value);
    } catch (error) {
      await prefs.reload();
      throw SessionStorageException(storageFull: isQuotaError(error));
    }
    if (!saved) {
      await prefs.reload();
      throw const SessionStorageException();
    }
  }

  @visibleForTesting
  static bool isQuotaError(Object error) =>
      error.toString().toLowerCase().contains('quota');

  /// 既定の値（空のよみがな・参加中・休みや早退なし・未設定の相手）を省いて、
  /// 保存する文字数を減らす。読み込むときは Player.fromJson が既定の値で補う。
  static String _encode(Session session) =>
      jsonEncode(_compact(session.toJson()));

  static Object? _compact(Object? value) {
    if (value is List) return value.map(_compact).toList();
    if (value is! Map<String, dynamic>) return value;
    if (value.containsKey('gender') && value.containsKey('name')) {
      return _compactPlayer(value);
    }
    return value.map((key, v) => MapEntry(key, _compact(v)));
  }

  static Map<String, dynamic> _compactPlayer(Map<String, dynamic> player) {
    const defaults = {
      'yomigana': '',
      'isActive': 1,
      'isMustRest': 0,
      'isEarlyDeparture': 0,
    };
    return {
      for (final entry in player.entries)
        if (entry.value != null && defaults[entry.key] != entry.value)
          entry.key: entry.value,
    };
  }
}

/// 試合履歴を保存できなかったことを表す。
class SessionStorageException implements Exception {
  /// ブラウザの保存容量が足りないために保存できなかったか。
  final bool storageFull;

  const SessionStorageException({this.storageFull = false});

  @override
  String toString() => storageFull
      ? 'ブラウザの保存容量が足りないため、試合履歴を保存できませんでした。'
          '試合画面の右上のメニューから、不要な試合や全履歴を削除してください。'
      : '試合履歴を保存できませんでした。もう一度お試しください。';
}
