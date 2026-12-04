import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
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
}
