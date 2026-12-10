import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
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
    expect(find.text('支払調整'), findsNothing);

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
    await tester.enterText(amount, '1200');
    await tester.pump();
    expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('場所代を追加'), findsNothing);
    expect(find.text('¥1200'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 500));
    final state = await repositories.expenseRepository.get();
    expect(state!.entries.single.total, 1200);
    tester.view.physicalSize = const Size(320, 844);
    await tester.pumpAndSettle();
    // ひとりの集金額を画面上部に大きく出し、合計を下に添える。
    expect(find.text('合計 ¥1200（0人）', findRichText: true), findsOneWidget);
    expect(find.textContaining('ひとり ¥', findRichText: true), findsOneWidget);
    expect(find.text('参加者がいないため配分できない費用があります'), findsOneWidget);
    final total = find.text('合計 ¥1200（0人）', findRichText: true);
    final addExpense = find.text('出費を追加');
    final settle = find.text('支払調整');
    expect(settle.hitTestable(), findsOneWidget);
    expect(addExpense.hitTestable(), findsOneWidget);
    expect(
        tester.getCenter(total).dy, lessThan(tester.getCenter(addExpense).dy));
    expect(tester.getCenter(addExpense).dy, tester.getCenter(settle).dy);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('費用計算メニュー'));
    await tester.pumpAndSettle();
    expect(find.text('在庫管理'), findsOneWidget);
    expect(find.text('履歴'), findsOneWidget);
    Navigator.of(tester.element(find.text('在庫管理'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('出費を追加'));
    await tester.pumpAndSettle();
    expect(find.text('消耗品を在庫から選ぶ'), findsOneWidget);
    await tester.tap(find.text('消耗品を手入力'));
    await tester.pumpAndSettle();
    expect(find.text('消耗品を追加'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
