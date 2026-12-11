import 'dart:convert';

import '../../infrastructure/persistence/app_repositories.dart';
import '../../domain/entities/court_settings.dart';
import '../../domain/entities/expense_item.dart';
import '../../domain/entities/gender.dart';
import '../../domain/entities/player.dart';
import '../../domain/entities/session.dart';
import '../../domain/entities/shuttle_stock.dart';
import '../../domain/entities/shuttle_usage_record.dart';
import '../settings/app_settings.dart';

/// バックアップのファイルが読めないときの理由。[message] は画面にそのまま出す。
class BackupFormatException implements Exception {
  final String message;

  const BackupFormatException(this.message);

  @override
  String toString() => message;
}

/// アプリのデータ一式。メンバー・試合履歴・試合の設定・費用・シャトルの在庫と消費記録、
/// 表示と費用の設定。
class AppBackup {
  static const app = 'game_member_generator';
  static const formatVersion = 1;

  final DateTime createdAt;
  final List<Player> players;
  final List<Session> sessions;
  final CourtSettings courtSettings;
  final ExpenseCalculationState? expense;
  final List<ShuttleStock> shuttleStocks;
  final List<ShuttleUsageRecord> shuttleUsageRecords;

  /// 表示と費用の設定。設定を入れる前の版で作ったバックアップにはない。
  final AppSettings? settings;

  const AppBackup({
    required this.createdAt,
    required this.players,
    required this.sessions,
    required this.courtSettings,
    required this.expense,
    required this.shuttleStocks,
    required this.shuttleUsageRecords,
    this.settings,
  });

  Map<String, dynamic> toJson() => {
        'app': app,
        'format': formatVersion,
        'createdAt': createdAt.toIso8601String(),
        'players': players.map((p) => p.toJson()).toList(),
        'sessions': sessions.map((s) => s.toJson()).toList(),
        'courtSettings': courtSettings.toJson(),
        'expense': expense?.toJson(),
        'shuttleStocks': shuttleStocks.map((s) => s.toJson()).toList(),
        'shuttleUsageRecords':
            shuttleUsageRecords.map((r) => r.toJson()).toList(),
        if (settings != null) 'settings': settings!.toJson(),
      };

  String encode() => const JsonEncoder.withIndent(' ').convert(toJson());

  /// 同じ名前（男女も同じ）のメンバーが複数いるときは、先に並んでいる方だけを残す。
  /// 外したメンバーを相手にしていたペアの設定は解除する。
  ({AppBackup backup, List<Player> skipped}) withoutDuplicateNames() {
    final seen = <(String, Gender)>{};
    final kept = <Player>[];
    final skipped = <Player>[];
    for (final player in players) {
      (seen.add((player.name.trim(), player.gender)) ? kept : skipped)
          .add(player);
    }
    if (skipped.isEmpty) return (backup: this, skipped: skipped);
    final removed = {for (final player in skipped) player.id};
    String? keep(String? id) => removed.contains(id) ? null : id;
    return (
      backup: AppBackup(
        createdAt: createdAt,
        players: [
          for (final player in kept)
            player.copyWith(
              excludedPartnerId: keep(player.excludedPartnerId),
              mixedPartnerId: keep(player.mixedPartnerId),
              sameGenderPartnerId: keep(player.sameGenderPartnerId),
            ),
        ],
        sessions: sessions,
        courtSettings: courtSettings,
        expense: expense,
        shuttleStocks: shuttleStocks,
        shuttleUsageRecords: shuttleUsageRecords,
        settings: settings,
      ),
      skipped: skipped,
    );
  }

  /// ファイルの中身を読む。読めないときは [BackupFormatException] を投げる。
  /// 途中まで読めても、一部だけを返すことはしない。
  static AppBackup decode(String content) {
    final Object? decoded;
    try {
      final text = content.isNotEmpty && content.codeUnitAt(0) == 0xFEFF
          ? content.substring(1)
          : content;
      decoded = jsonDecode(text);
    } on FormatException {
      throw const BackupFormatException('バックアップのファイルではありません。');
    }
    if (decoded is! Map || decoded['app'] != app) {
      throw const BackupFormatException('バックアップのファイルではありません。');
    }
    final format = decoded['format'];
    if (format is! int || format > formatVersion) {
      throw const BackupFormatException(
          '新しい版のアプリで作ったバックアップです。アプリを更新してから復元してください。');
    }
    try {
      List<Map<String, dynamic>> list(String key) =>
          ((decoded as Map)[key] as List? ?? const [])
              .map((item) => Map<String, dynamic>.from(item as Map))
              .toList();
      final expense = decoded['expense'];
      final settings = decoded['settings'];
      return AppBackup(
        createdAt: DateTime.parse(decoded['createdAt'] as String),
        players: list('players').map(Player.fromJson).toList(),
        sessions: list('sessions').map(Session.fromJson).toList(),
        courtSettings: CourtSettings.fromJson(
            Map<String, dynamic>.from(decoded['courtSettings'] as Map)),
        expense: expense == null
            ? null
            : ExpenseCalculationState.fromJson(
                Map<String, dynamic>.from(expense as Map)),
        shuttleStocks:
            list('shuttleStocks').map(ShuttleStock.fromJson).toList(),
        shuttleUsageRecords: list('shuttleUsageRecords')
            .map(ShuttleUsageRecord.fromJson)
            .toList(),
        settings: settings is Map
            ? AppSettings.fromJson(Map<String, dynamic>.from(settings))
            : null,
      );
    } catch (_) {
      throw const BackupFormatException('バックアップのファイルが壊れているため、読み込めません。');
    }
  }
}

/// データ一式を書き出し、別の環境で元に戻す。
class AppBackupService {
  final AppRepositories repositories;

  const AppBackupService(this.repositories);

  Future<AppBackup> collect({DateTime? now}) async => AppBackup(
        createdAt: now ?? DateTime.now(),
        players: await repositories.playerRepository.getAll(),
        sessions: await repositories.sessionRepository.getAll(),
        courtSettings: await repositories.courtSettingsRepository.get(),
        expense: await repositories.expenseRepository.get(),
        shuttleStocks: await repositories.shuttleStockRepository.getAll(),
        shuttleUsageRecords: await repositories.shuttleUsageRepository.getAll(),
        settings: appSettings.value,
      );

  /// 今のデータをすべて [backup] の内容に置き換える。
  /// 同じ名前のメンバーが重複しているときは先の方だけを入れ、入れなかった
  /// メンバーを返す。
  /// 途中で失敗したときは、置き換える前のデータに戻してから例外を投げ直す。
  Future<List<Player>> restore(AppBackup backup) async {
    final cleaned = backup.withoutDuplicateNames();
    final previous = await collect();
    try {
      await _replaceAll(cleaned.backup);
    } catch (_) {
      await _replaceAll(previous);
      rethrow;
    }
    return cleaned.skipped;
  }

  Future<void> _replaceAll(AppBackup backup) async {
    final players = repositories.playerRepository;
    final current = await players.getAll();
    if (current.isNotEmpty) {
      await players.removeAll(current.map((p) => p.id).toList());
    }
    if (backup.players.isNotEmpty) await players.addAll(backup.players);

    await repositories.sessionRepository.replaceAll(backup.sessions);
    await repositories.courtSettingsRepository.update(backup.courtSettings);
    await repositories.expenseRepository.save(backup.expense ??
        ExpenseCalculationState(entries: [], useGenderSplit: false));

    final stocks = repositories.shuttleStockRepository;
    for (final stock in await stocks.getAll()) {
      if (stock.id != null) await stocks.delete(stock.id!);
    }
    for (final stock in backup.shuttleStocks) {
      await stocks.save(stock);
    }

    final usage = repositories.shuttleUsageRepository;
    for (final record in await usage.getAll()) {
      if (record.id != null) await usage.delete(record.id!);
    }
    for (final record in backup.shuttleUsageRecords) {
      await usage.save(record);
    }

    // 設定のない古いバックアップからは、今の設定をそのまま使う。
    if (backup.settings != null) await appSettings.update(backup.settings!);
  }
}
