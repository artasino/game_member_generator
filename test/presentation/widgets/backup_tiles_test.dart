import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/infrastructure/persistence/repository_provider_web.dart';
import 'package:game_member_generator/presentation/di/app_scope.dart';
import 'package:game_member_generator/presentation/screens/backup_section.dart';
import 'package:game_member_generator/presentation/services/app_backup_service.dart';
import 'package:game_member_generator/presentation/services/text_file_exchange.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFiles implements TextFileExchange {
  String? saved;
  String? savedName;
  String? toPick;

  @override
  Future<bool> save({
    required String content,
    required String fileName,
    required String extension,
    required String mimeType,
  }) async {
    saved = content;
    savedName = fileName;
    return true;
  }

  @override
  Future<({String content, String? extension, String name, int size})?> pick(
          List<String> extensions) async =>
      toPick == null
          ? null
          : (content: toPick!, extension: 'json', name: 'b.json', size: 1);
}

class _Names extends StatelessWidget {
  const _Names();

  @override
  Widget build(BuildContext context) {
    final notifier = AppScope.of(context).playerNotifier;
    return ListenableBuilder(
      listenable: notifier,
      builder: (context, _) =>
          Text('名簿: ${notifier.players.map((p) => p.name).join('、')}'),
    );
  }
}

void main() {
  testWidgets('a written backup restores the members after confirmation',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.add(const Player(
        id: 'a', name: '青木', yomigana: 'あおき', gender: Gender.male));
    final files = _FakeFiles();
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: MaterialApp(
        home: Scaffold(
          body: Column(children: [
            const _Names(),
            BackupTiles(files: files),
          ]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('名簿: 青木'), findsOneWidget);

    await tester.tap(find.text('バックアップを書き出す'));
    await tester.pumpAndSettle();
    expect(find.text('バックアップを書き出しました'), findsOneWidget);
    expect(files.savedName,
        matches(RegExp(r'^game_member_backup_\d{8}_\d{4}\.json$')));
    expect(AppBackup.decode(files.saved!).players.single.name, '青木');

    // 書き出したあとに名簿が変わっても、復元すると書き出したときに戻る。
    await AppScope.of(tester.element(find.byType(_Names)))
        .playerNotifier
        .addPlayer(const Player(
            id: 'b', name: '馬場', yomigana: 'ばば', gender: Gender.male));
    await tester.pumpAndSettle();
    expect(find.text('名簿: 青木、馬場'), findsOneWidget);
    files.toPick = files.saved;
    await tester.tap(find.text('バックアップから復元'));
    await tester.pumpAndSettle();
    expect(find.textContaining('メンバー 1人・試合 0試合'), findsOneWidget);
    await tester.tap(find.text('置き換えて復元'));
    await tester.pumpAndSettle();
    expect(find.text('復元しました'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('名簿: 青木'), findsOneWidget);
    expect(
        (await repositories.playerRepository.getAll()).map((p) => p.id), ['a']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a file that is not a backup is explained and changes nothing',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    final files = _FakeFiles()..toPick = 'id,name\n1,青木';
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: MaterialApp(home: Scaffold(body: BackupTiles(files: files))),
    ));
    await tester.tap(find.text('バックアップから復元'));
    await tester.pumpAndSettle();
    expect(find.text('復元できません'), findsOneWidget);
    expect(find.text('バックアップのファイルではありません。'), findsOneWidget);
    expect(find.text('置き換えて復元'), findsNothing);
  });
}
