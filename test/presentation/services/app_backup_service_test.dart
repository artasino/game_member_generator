import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/court_settings.dart';
import 'package:game_member_generator/domain/entities/expense_item.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/shuttle_stock.dart';
import 'package:game_member_generator/domain/entities/shuttle_usage_record.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/repository/session_repository/session_history_repository.dart';
import 'package:game_member_generator/infrastructure/persistence/app_repositories.dart';
import 'package:game_member_generator/infrastructure/persistence/repository_provider_web.dart';
import 'package:game_member_generator/presentation/services/app_backup_service.dart';
import 'package:game_member_generator/presentation/settings/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

const players = [
  Player(id: 'a', name: '青木', yomigana: 'あおき', gender: Gender.male),
  Player(id: 'b', name: '馬場', yomigana: 'ばば', gender: Gender.male),
  Player(id: 'c', name: '千葉', yomigana: 'ちば', gender: Gender.female),
  Player(
      id: 'd',
      name: '土井',
      yomigana: 'どい',
      gender: Gender.female,
      lateArrivalRound: 2),
];

/// 4人で1試合、メンバー・試合履歴・設定・費用・在庫・消費記録を入れる。
Future<void> fill(AppRepositories r) async {
  await r.playerRepository.addAll(players);
  await r.sessionRepository.add(Session(1, [
    Game(
        MatchType.mixedDoubles,
        const Team(
            Player(id: 'a', name: '青木', yomigana: 'あおき', gender: Gender.male),
            Player(id: 'c', name: '千葉', yomigana: 'ちば', gender: Gender.female)),
        const Team(
            Player(id: 'b', name: '馬場', yomigana: 'ばば', gender: Gender.male),
            Player(
                id: 'd', name: '土井', yomigana: 'どい', gender: Gender.female))),
  ]));
  await r.courtSettingsRepository.update(const CourtSettings(
      [MatchType.mixedDoubles, MatchType.maleDoubles],
      autoCourtCount: 2));
  await r.expenseRepository.save(ExpenseCalculationState(
    entries: [
      ExpenseEntry(
          name: '場所代', type: ExpenseType.court, amount: 4000, payerId: 'b'),
    ],
    useGenderSplit: true,
    manualMaleCollection: 1100,
  ));
  await r.shuttleStockRepository.save(ShuttleStock(
      id: 7,
      name: 'エアロセンサ700',
      unitPrice: 4800,
      isPerDozen: true,
      payerId: 'a',
      purchaseDate: DateTime(2026, 12, 1)));
  await r.shuttleUsageRepository.save(ShuttleUsageRecord(
      id: 3,
      date: DateTime(2026, 12, 8),
      totalShuttles: 6,
      matchTypeCounts: const {MatchType.mixedDoubles: 1}));
}

void main() {
  tearDown(() => appSettings.value = const AppSettings());

  test('duplicate names keep the first member and report the others', () async {
    SharedPreferences.setMockInitialValues({});
    final source = await createRepositories();
    final json = (await AppBackupService(source).collect()).toJson();
    json['players'] = [
      const Player(
              id: 'first',
              name: '佐藤',
              yomigana: 'さとう',
              gender: Gender.male,
              excludedPartnerId: 'later')
          .toJson(),
      const Player(
              id: 'woman', name: '佐藤', yomigana: 'さとう', gender: Gender.female)
          .toJson(),
      const Player(
              id: 'later',
              name: ' 佐藤 ',
              yomigana: 'さとう',
              gender: Gender.male,
              excludedPartnerId: 'first')
          .toJson(),
    ];

    SharedPreferences.setMockInitialValues({});
    final target = await createRepositories();
    final skipped = await AppBackupService(target)
        .restore(AppBackup.decode(jsonEncode(json)));

    expect(skipped.map((p) => p.id), ['later']);
    final restored = await target.playerRepository.getAll();
    expect(restored.map((p) => p.id), unorderedEquals(['first', 'woman']));
    // 外したメンバーを相手にしていた設定は残さない。
    expect(
        restored.firstWhere((p) => p.id == 'first').excludedPartnerId, isNull);
  });

  test('a backup carries the display and expense settings', () async {
    SharedPreferences.setMockInitialValues({});
    final source = await createRepositories();
    const chosen = AppSettings(
        themeColor: ThemeColorOption.sumi,
        genderColor: GenderColorOption.blueOrange,
        roundingUnit: 50);
    appSettings.value = chosen;
    final content = (await AppBackupService(source).collect()).encode();

    appSettings.value = const AppSettings();
    await AppBackupService(source).restore(AppBackup.decode(content));
    expect(appSettings.value, chosen);
  });

  test('a backup made before settings existed keeps the current settings',
      () async {
    SharedPreferences.setMockInitialValues({});
    final source = await createRepositories();
    final old = (await AppBackupService(source).collect()).toJson()
      ..remove('settings');
    const current = AppSettings(textSize: TextSizeOption.large);
    appSettings.value = current;

    await AppBackupService(source).restore(AppBackup.decode(jsonEncode(old)));
    expect(appSettings.value, current);
  });

  test('a backup restores members, history, settings, expenses and shuttles',
      () async {
    SharedPreferences.setMockInitialValues({});
    final source = await createRepositories();
    await fill(source);
    final content =
        (await AppBackupService(source).collect(now: DateTime(2026, 12, 9)))
            .encode();

    // 別の端末で、すでに別のデータが入っている状態から復元する。
    SharedPreferences.setMockInitialValues({});
    final target = await createRepositories();
    await target.playerRepository.add(const Player(
        id: 'x', name: '別人', yomigana: 'べつじん', gender: Gender.male));
    await target.shuttleStockRepository.save(ShuttleStock(
        id: 1,
        name: '古い在庫',
        unitPrice: 1,
        isPerDozen: false,
        purchaseDate: DateTime(2020)));
    final backup = AppBackup.decode(content);
    expect(backup.createdAt, DateTime(2026, 12, 9));
    await AppBackupService(target).restore(backup);

    expect(await target.playerRepository.getAll(), players);
    final sessions = await target.sessionRepository.getAll();
    expect(sessions.single.games.single.teamA.player1.id, 'a');
    expect(sessions.single.games.single.type, MatchType.mixedDoubles);
    final settings = await target.courtSettingsRepository.get();
    expect(
        settings.matchTypes, [MatchType.mixedDoubles, MatchType.maleDoubles]);
    expect(settings.autoCourtCount, 2);
    final expense = (await target.expenseRepository.get())!;
    expect(expense.useGenderSplit, isTrue);
    expect(expense.manualMaleCollection, 1100);
    // 立替えた人は、同じメンバーのまま対応している。
    expect(expense.entries.single.payerId, 'b');
    expect(expense.entries.single.total, 4000);
    final stocks = await target.shuttleStockRepository.getAll();
    expect(
        stocks.map((s) => (s.id, s.name, s.payerId)), [(7, 'エアロセンサ700', 'a')]);
    final usage = await target.shuttleUsageRepository.getAll();
    expect(usage.single.totalShuttles, 6);
    expect(usage.single.matchTypeCounts, {MatchType.mixedDoubles: 1});
  });

  test('files that are not a backup are rejected with a reason', () {
    String reason(String content) {
      try {
        AppBackup.decode(content);
      } on BackupFormatException catch (error) {
        return error.message;
      }
      return 'no error';
    }

    expect(reason('名前,性別'), 'バックアップのファイルではありません。');
    expect(reason('[{"id":"a"}]'), 'バックアップのファイルではありません。');
    expect(reason('{"app":"game_member_generator","format":2}'),
        contains('アプリを更新'));
    expect(reason('{"app":"game_member_generator","format":1}'),
        contains('壊れている'));
  });

  test('a failed restore puts the previous data back', () async {
    SharedPreferences.setMockInitialValues({});
    final source = await createRepositories();
    await fill(source);
    final backup = await AppBackupService(source).collect();

    SharedPreferences.setMockInitialValues({});
    final web = await createRepositories();
    const kept =
        Player(id: 'x', name: '別人', yomigana: 'べつじん', gender: Gender.male);
    await web.playerRepository.add(kept);
    final failing = _FailOnceSessions(web.sessionRepository);
    final target = AppRepositories(
      playerRepository: web.playerRepository,
      sessionRepository: failing,
      courtSettingsRepository: web.courtSettingsRepository,
      shuttleStockRepository: web.shuttleStockRepository,
      shuttleUsageRepository: web.shuttleUsageRepository,
      expenseRepository: web.expenseRepository,
    );

    await expectLater(
        AppBackupService(target).restore(backup), throwsStateError);
    expect(await web.playerRepository.getAll(), [kept]);
    expect(await web.sessionRepository.getAll(), isEmpty);
  });
}

class _FailOnceSessions implements SessionHistoryRepository {
  _FailOnceSessions(this.inner);

  final SessionHistoryRepository inner;
  bool _failed = false;

  @override
  Future<void> replaceAll(List<Session> sessions) async {
    if (!_failed) {
      _failed = true;
      throw StateError('disk full');
    }
    await inner.replaceAll(sessions);
  }

  @override
  Future<List<Session>> getAll() => inner.getAll();
  @override
  Future<void> add(Session session) => inner.add(session);
  @override
  Future<void> update(Session session) => inner.update(session);
  @override
  Future<void> delete(int sessionIndex) => inner.delete(sessionIndex);
  @override
  Future<void> clear() => inner.clear();
}
