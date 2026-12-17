import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/infrastructure/persistence/repository_provider_web.dart';
import 'package:game_member_generator/presentation/di/app_scope.dart';
import 'package:game_member_generator/presentation/screens/player_list_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'duplicate name leaves registration open with the requested error',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.add(const Player(
      id: 'existing',
      name: '佐藤',
      yomigana: 'さとう',
      gender: Gender.male,
      isActive: true,
    ));
    await repositories.playerRepository.add(const Player(
      id: 'another',
      name: '鈴木',
      yomigana: 'すずき',
      gender: Gender.male,
      isActive: true,
    ));

    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '佐藤');
    await tester.pumpAndSettle();
    final summary = find.text('検索 1件 ｜ 本日の参加 2人');
    expect(tester.widget<Text>(summary).maxLines, 1);
    await tester.tap(find.byTooltip('検索をクリア'));
    await tester.pumpAndSettle();
    expect(summary, findsNothing);
    await tester.tap(find.byTooltip('新規追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1人ずつ登録'));
    await tester.pumpAndSettle();

    final name = find.widgetWithText(TextField, '名前');
    await tester.enterText(name, '佐藤');
    await tester.enterText(find.widgetWithText(TextField, 'よみがな'), 'さとう');
    final register = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('登録'),
    );
    await tester.tap(register);
    await tester.pumpAndSettle();

    expect(find.text('全く同じ名前があります。区別できる名前をつけてください'), findsOneWidget);
    expect(find.text('メンバー登録'), findsOneWidget);
    expect(await repositories.playerRepository.getAll(), hasLength(2));

    await tester.tap(find.byTooltip('女性'));
    await tester.pumpAndSettle();
    expect(find.text('全く同じ名前があります。区別できる名前をつけてください'), findsNothing);
    await tester.tap(register);
    await tester.pumpAndSettle();

    expect(find.text('メンバー登録'), findsNothing);
    expect(await repositories.playerRepository.getAll(), hasLength(3));
  });

  testWidgets('selecting a fixed partner saves the link for both members',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.addAll([
      const Player(id: 'a', name: '田中', yomigana: 'たなか', gender: Gender.male),
      const Player(id: 'b', name: '佐藤', yomigana: 'さとう', gender: Gender.male),
      const Player(id: 'x', name: '鈴木', yomigana: 'すずき', gender: Gender.female),
    ]);
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();

    Future<void> editTanaka() async {
      await tester.longPress(find.text('田中').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('メンバー情報を編集'));
      await tester.pumpAndSettle();
    }

    Future<void> select(String label, String name) async {
      final field = find.text(label);
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      final sheet = find.byType(DraggableScrollableSheet);
      await tester.tap(find.descendant(of: sheet, matching: find.text(name)));
      await tester.pumpAndSettle();
    }

    await editTanaka();
    await select('同性の固定ペア', '佐藤');
    await select('混合の固定ペア', '鈴木');
    await tester.tap(find.text('更新'));
    await tester.pumpAndSettle();

    final players = {
      for (final player in await repositories.playerRepository.getAll())
        player.id: player,
    };
    expect(players['a']!.sameGenderPartnerId, 'b');
    expect(players['b']!.sameGenderPartnerId, 'a');
    expect(players['a']!.mixedPartnerId, 'x');
    expect(players['x']!.mixedPartnerId, 'a');

    await editTanaka();
    await select('同性の固定ペア', '現在のペア設定を解除する');
    await tester.tap(find.text('更新'));
    await tester.pumpAndSettle();
    final updated = {
      for (final player in await repositories.playerRepository.getAll())
        player.id: player,
    };
    expect(updated['a']!.sameGenderPartnerId, isNull);
    expect(updated['b']!.sameGenderPartnerId, isNull);
    expect(updated['a']!.mixedPartnerId, 'x');
    expect(updated['x']!.mixedPartnerId, 'a');

    await repositories.playerRepository.remove('x');
    final remaining = await repositories.playerRepository.getAll();
    expect(remaining.firstWhere((player) => player.id == 'a').mixedPartnerId,
        isNull);
  });

  testWidgets('late arrival requires a valid first match number',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('新規追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1人ずつ登録'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '名前'), '田中');
    await tester.enterText(find.widgetWithText(TextField, 'よみがな'), 'たなか');

    final lateSwitch = find.widgetWithText(SwitchListTile, '遅刻');
    await tester.ensureVisible(lateSwitch);
    await tester.tap(lateSwitch);
    await tester.pumpAndSettle();
    final arrivalField = find.widgetWithText(TextFormField, '何試合目から参加');
    await tester.ensureVisible(arrivalField);
    await tester.enterText(arrivalField, '0');
    final register = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('登録'),
    );
    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(find.text('1以上の試合番号を入力してください。'), findsOneWidget);
    await tester.enterText(arrivalField, '5');
    await tester.tap(register);
    await tester.pumpAndSettle();

    expect(
        (await repositories.playerRepository.getAll()).single.lateArrivalRound,
        5);
    expect(find.text('第5試合から参加'), findsWidgets);
  });

  testWidgets('long press can set and clear late arrival', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.add(const Player(
      id: 'member',
      name: '田中',
      yomigana: 'たなか',
      gender: Gender.male,
      isActive: true,
    ));
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();

    Future<void> openLateArrival() async {
      await tester.longPress(find.text('田中').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('遅刻'));
      await tester.pumpAndSettle();
    }

    await openLateArrival();
    final field = find.widgetWithText(TextFormField, '何試合目から参加');
    expect(tester.widget<TextFormField>(field).controller!.text, '1');
    await tester.enterText(field, '0');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('1以上の試合番号を入力してください。'), findsOneWidget);
    await tester.enterText(field, '3');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(
        (await repositories.playerRepository.getAll()).single.lateArrivalRound,
        3);

    await openLateArrival();
    expect(tester.widget<TextFormField>(field).controller!.text, '3');
    await tester.tap(find.text('遅刻を解除'));
    await tester.pumpAndSettle();
    final member = (await repositories.playerRepository.getAll()).single;
    expect(member.lateArrivalRound, isNull);
    expect(member.isActive, isTrue);
  });

  testWidgets('late arrival offers the next and the following match',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    const others = [
      Player(id: 'a', name: 'A', yomigana: 'a', gender: Gender.male),
      Player(id: 'b', name: 'B', yomigana: 'b', gender: Gender.male),
      Player(id: 'c', name: 'C', yomigana: 'c', gender: Gender.male),
      Player(id: 'd', name: 'D', yomigana: 'd', gender: Gender.male),
    ];
    await repositories.playerRepository.addAll([
      ...others,
      const Player(
        id: 'member',
        name: '田中',
        yomigana: 'たなか',
        gender: Gender.male,
        isActive: true,
      ),
    ]);
    for (final round in [1, 2]) {
      await repositories.sessionRepository.add(Session(round, [
        Game(MatchType.maleDoubles, Team(others[0], others[1]),
            Team(others[2], others[3])),
      ]));
    }
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('田中').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('遅刻'));
    await tester.pumpAndSettle();

    final field = find.widgetWithText(TextFormField, '何試合目から参加');
    final next = find.widgetWithText(ChoiceChip, '次の試合から（第3試合）');
    final following = find.widgetWithText(ChoiceChip, 'その次から（第4試合）');
    expect(tester.widget<TextFormField>(field).controller!.text, '3');
    expect(tester.widget<ChoiceChip>(next).selected, isTrue);
    expect(tester.widget<ChoiceChip>(following).selected, isFalse);

    await tester.tap(following);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(field).controller!.text, '4');
    expect(tester.widget<ChoiceChip>(following).selected, isTrue);

    // 自由入力もできる。入力が選択肢と違えば、どちらも選ばれていない。
    await tester.enterText(field, '6');
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(next).selected, isFalse);
    expect(tester.widget<ChoiceChip>(following).selected, isFalse);

    await tester.tap(following);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final member = (await repositories.playerRepository.getAll())
        .firstWhere((p) => p.id == 'member');
    expect(member.lateArrivalRound, 4);
  });

  testWidgets('daily removal can be undone and registration deletion confirms',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.add(const Player(
      id: 'member',
      name: '田中',
      yomigana: 'たなか',
      gender: Gender.male,
    ));
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('田中').first);
    await tester.pumpAndSettle();
    expect(find.text('メンバーを削除'), findsNothing);
    expect(find.text('メンバー登録を削除'), findsNothing);
    await tester.tap(find.text('今日の参加から外す'));
    await tester.pumpAndSettle();
    expect((await repositories.playerRepository.getAll()).single.isActive,
        isFalse);
    await tester.tap(find.text('元に戻す'));
    await tester.pumpAndSettle();
    expect(
        (await repositories.playerRepository.getAll()).single.isActive, isTrue);

    await tester.longPress(find.text('田中').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('メンバー情報を編集'));
    await tester.pumpAndSettle();
    final delete = find.widgetWithText(TextButton, 'メンバー登録を削除');
    await tester.ensureVisible(delete);
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('田中さんのメンバー登録を削除しますか？'), findsOneWidget);
    expect(await repositories.playerRepository.getAll(), hasLength(1));
    await tester.tap(find.text('削除'));
    await tester.pumpAndSettle();
    expect(await repositories.playerRepository.getAll(), isEmpty);
  });

  testWidgets('pairs can be set from the long-press menu without the editor',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.addAll([
      const Player(id: 'a', name: '田中', yomigana: 'たなか', gender: Gender.male),
      const Player(id: 'b', name: '佐藤', yomigana: 'さとう', gender: Gender.male),
      const Player(id: 'x', name: '鈴木', yomigana: 'すずき', gender: Gender.female),
    ]);
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();

    Future<void> pick(String label, String name) async {
      await tester.longPress(find.text('田中').first);
      await tester.pumpAndSettle();
      final row = find.text(label);
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      final sheet = find.byType(DraggableScrollableSheet);
      await tester.tap(find.descendant(of: sheet, matching: find.text(name)));
      await tester.pumpAndSettle();
    }

    Future<Map<String, Player>> saved() async => {
          for (final player in await repositories.playerRepository.getAll())
            player.id: player,
        };

    await pick('同性の固定ペア', '佐藤');
    expect(find.text('田中さんの同性の固定ペアを佐藤さんにしました'), findsOneWidget);
    var players = await saved();
    expect(players['a']!.sameGenderPartnerId, 'b');
    expect(players['b']!.sameGenderPartnerId, 'a');

    await pick('同時出場制限', '鈴木');
    players = await saved();
    expect(players['a']!.excludedPartnerId, 'x');
    expect(players['x']!.excludedPartnerId, 'a');

    await pick('同性の固定ペア', '現在のペア設定を解除する');
    players = await saved();
    expect(players['a']!.sameGenderPartnerId, isNull);
    expect(players['b']!.sameGenderPartnerId, isNull);
    expect(players['a']!.excludedPartnerId, 'x');
  });

  testWidgets('メンバー画面のメニューは、メンバー一覧の読み込み・書き出しと分かる名前にする', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.add(const Player(
      id: 'p1',
      name: '佐藤',
      yomigana: 'さとう',
      gender: Gender.male,
      isActive: true,
    ));
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    // 「その他」のバックアップ（全データ）と取り違えないよう、メンバー一覧だけだと書く。
    expect(find.text('メンバー一覧を読み込む'), findsOneWidget);
    expect(find.text('メンバー一覧を書き出す'), findsOneWidget);
    expect(find.text('データをインポート'), findsNothing);
    expect(find.text('データをエクスポート'), findsNothing);

    await tester.tap(find.text('メンバー一覧を読み込む'));
    await tester.pumpAndSettle();
    expect(find.text('ファイルから読み込む'), findsOneWidget);
  });
}
