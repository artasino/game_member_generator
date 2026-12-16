import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/infrastructure/persistence/repository_provider_web.dart';
import 'package:game_member_generator/presentation/di/app_scope.dart';
import 'package:game_member_generator/presentation/screens/shuttle_calculation_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('adding a court expense only saves the completed draft',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: MaterialApp(
        home: ShuttleCalculationScreen(
          shuttleRepository: repositories.shuttleUsageRepository,
          stockRepository: repositories.shuttleStockRepository,
          expenseRepository: repositories.expenseRepository,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    // 何もないときは、画面の中央のボタンから追加できる。
    expect(find.widgetWithText(FilledButton, '出費を追加'), findsOneWidget);
    expect(find.text('精算'), findsNothing);

    Future<void> openCourtExpense() async {
      await tester.tap(find.text('出費を追加'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('場所代'));
      await tester.pumpAndSettle();
      expect(find.text('場所代を追加'), findsOneWidget);
    }

    final amount = find.widgetWithText(TextFormField, '金額');
    final add = find.widgetWithText(FilledButton, '追加');
    await openCourtExpense();
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    await tester.enterText(amount, '900');
    final formContext = tester.element(amount);
    Navigator.of(formContext).pop();
    await tester.pumpAndSettle();
    expect(find.text('出費はまだありません'), findsOneWidget);
    expect(find.textContaining('ひとりあたりの金額を計算します'), findsOneWidget);

    await openCourtExpense();
    await tester.enterText(amount, '12000');
    await tester.pump();
    expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('場所代を追加'), findsNothing);
    expect(find.text('¥12,000'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 500));
    final state = await repositories.expenseRepository.get();
    expect(state!.entries.single.total, 12000);
    tester.view.physicalSize = const Size(320, 844);
    await tester.pumpAndSettle();
    // ひとりの集金額を画面上部に大きく出し、合計を下に添える。
    expect(find.text('合計 ¥12,000（0人）', findRichText: true), findsOneWidget);
    expect(find.textContaining('ひとり ¥', findRichText: true), findsOneWidget);
    expect(find.text('参加者がいないため配分できない費用があります'), findsOneWidget);
    final total = find.text('合計 ¥12,000（0人）', findRichText: true);
    final addExpense = find.text('出費を追加');
    final settle = find.text('精算');
    expect(settle.hitTestable(), findsOneWidget);
    expect(addExpense.hitTestable(), findsOneWidget);
    expect(
        tester.getCenter(total).dy, lessThan(tester.getCenter(addExpense).dy));
    expect(tester.getCenter(addExpense).dy, tester.getCenter(settle).dy);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('費用計算メニュー'));
    await tester.pumpAndSettle();
    expect(find.text('シャトル在庫'), findsOneWidget);
    expect(find.text('シャトル消費履歴'), findsOneWidget);
    Navigator.of(tester.element(find.text('シャトル在庫'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('出費を追加'));
    await tester.pumpAndSettle();
    expect(find.text('消耗品を在庫から選ぶ'), findsOneWidget);
    await tester.tap(find.text('消耗品を手入力'));
    await tester.pumpAndSettle();
    expect(find.text('消耗品を追加'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('精算は、シャトルを使ったときだけ記録でき、閉じてから結果を知らせる', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.addAll([
      for (var i = 0; i < 3; i++)
        Player(id: 'p$i', name: '選手$i', yomigana: '', gender: Gender.male),
    ]);
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: MaterialApp(
        home: ShuttleCalculationScreen(
          shuttleRepository: repositories.shuttleUsageRepository,
          stockRepository: repositories.shuttleStockRepository,
          expenseRepository: repositories.expenseRepository,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // 場所代だけ。金額の欄にすぐ入力できる。
    await tester.tap(find.text('出費を追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('場所代'));
    await tester.pumpAndSettle();
    final amount = find.widgetWithText(TextFormField, '金額');
    expect(
        tester
            .widget<EditableText>(find.descendant(
                of: amount, matching: find.byType(EditableText)))
            .focusNode
            .hasFocus,
        isTrue);
    await tester.enterText(amount, '1000');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '追加'));
    await tester.pumpAndSettle();
    // 3人で ¥400 ずつ集めると ¥200 余る。精算を開かなくても見える。
    expect(find.text('余り ¥200'), findsOneWidget);

    await tester.tap(find.text('精算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('の使用を記録'), findsNothing);
    expect(find.text('支払った人が未設定'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // シャトルを使ったら記録できる。
    await tester.tap(find.text('出費を追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('消耗品を手入力'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, '単価'), '3600');
    await tester.enterText(find.widgetWithText(TextFormField, '使用数'), '6');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('精算'));
    await tester.pumpAndSettle();
    final record = find.text('シャトル6個の使用を記録');
    await tester.ensureVisible(record);
    await tester.tap(record);
    await tester.pumpAndSettle();
    expect(find.text('消費記録を保存しました'), findsOneWidget);
    final history = await repositories.shuttleUsageRepository.getAll();
    expect(history.single.totalShuttles, 6);
  });

  testWidgets('出費を削除しても元に戻せる', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: MaterialApp(
        home: ShuttleCalculationScreen(
          shuttleRepository: repositories.shuttleUsageRepository,
          stockRepository: repositories.shuttleStockRepository,
          expenseRepository: repositories.expenseRepository,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('出費を追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('場所代'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, '金額'), '1500');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '追加'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('¥1,500'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('削除'));
    await tester.pumpAndSettle();
    expect(find.text('出費はまだありません'), findsOneWidget);
    await tester.tap(find.text('元に戻す'));
    await tester.pumpAndSettle();
    expect(find.text('¥1,500'), findsOneWidget);
  });

  testWidgets('支払った人は、検索できる一覧から選ぶ', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.addAll([
      Player(id: 'a', name: '佐藤', yomigana: 'さとう', gender: Gender.male),
      Player(id: 'b', name: '鈴木', yomigana: 'すずき', gender: Gender.female),
      Player(id: 'c', name: '高橋', yomigana: 'たかはし', gender: Gender.male),
    ]);
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: MaterialApp(
        home: ShuttleCalculationScreen(
          shuttleRepository: repositories.shuttleUsageRepository,
          stockRepository: repositories.shuttleStockRepository,
          expenseRepository: repositories.expenseRepository,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('出費を追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('場所代'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, '金額'), '2000');
    await tester.pump();

    await tester.tap(find.text('未設定'));
    await tester.pumpAndSettle();
    expect(find.text('男性'), findsOneWidget);
    expect(find.text('女性'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '名前・よみがなで検索'), 'すず');
    await tester.pumpAndSettle();
    expect(find.text('佐藤'), findsNothing);
    await tester.tap(find.text('鈴木'));
    await tester.pumpAndSettle();
    expect(find.text('鈴木'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '追加'));
    await tester.pumpAndSettle();
    expect(find.text('鈴木が支払い'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    final state = await repositories.expenseRepository.get();
    expect(state!.entries.single.payerId, 'b');
  });

  testWidgets('在庫は名称と単価を入れるまで保存できず、空のときは画面が小さい', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: MaterialApp(
        home: ShuttleCalculationScreen(
          shuttleRepository: repositories.shuttleUsageRepository,
          stockRepository: repositories.shuttleStockRepository,
          expenseRepository: repositories.expenseRepository,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('費用計算メニュー'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('シャトル在庫'));
    await tester.pumpAndSettle();
    final dialogBox = find
        .descendant(
            of: find.byType(AlertDialog), matching: find.byType(Material))
        .first;
    expect(tester.getSize(dialogBox).height, lessThan(400));

    await tester.tap(find.text('追加'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, '保存する');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(find.widgetWithText(TextField, '名称'), 'エアロセンサ700');
    await tester.enterText(find.widgetWithText(TextField, '単価'), '4800');
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('エアロセンサ700'), findsOneWidget);
    expect(find.text('¥4,800 / ダース', findRichText: true), findsOneWidget);
  });
}
