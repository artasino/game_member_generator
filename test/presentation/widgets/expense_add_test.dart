import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/infrastructure/persistence/repository_provider_web.dart';
import 'package:game_member_generator/presentation/di/app_scope.dart';
import 'package:game_member_generator/presentation/screens/shuttle_calculation_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('adding a court expense only saves the completed draft',
      (tester) async {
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
    expect(find.text('出費項目がありません'), findsOneWidget);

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
  });
}
