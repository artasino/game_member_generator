import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/infrastructure/persistence/repository_provider_web.dart';
import 'package:game_member_generator/presentation/di/app_scope.dart';
import 'package:game_member_generator/presentation/screens/player_list_screen.dart';
import 'package:game_member_generator/presentation/widgets/common_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('today status lists late, resting and leaving members',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repositories = await createRepositories();
    await repositories.playerRepository.addAll(const [
      Player(
          id: 'late',
          name: '遅野',
          yomigana: 'おその',
          gender: Gender.male,
          isActive: true,
          lateArrivalRound: 3),
      Player(
          id: 'rest',
          name: '休田',
          yomigana: 'やすみだ',
          gender: Gender.female,
          isActive: true,
          isMustRest: true),
      Player(
          id: 'early',
          name: '早川',
          yomigana: 'はやかわ',
          gender: Gender.male,
          isActive: true,
          isEarlyDeparture: true),
      Player(
          id: 'normal',
          name: '普通',
          yomigana: 'ふつう',
          gender: Gender.female,
          isActive: true),
      Player(
          id: 'absent',
          name: '欠席',
          yomigana: 'けっせき',
          gender: Gender.male,
          isActive: false,
          lateArrivalRound: 2),
    ]);
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: PlayerListScreen()),
    ));
    await tester.pumpAndSettle();

    final button = find.byTooltip('今日の参加状態');
    expect(button, findsOneWidget);
    // 今日の参加者のうち、状態が付いている3人。欠席者は数えない。
    expect(find.descendant(of: button, matching: find.text('遅刻など 3人')),
        findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('今日の参加状態（参加 4人）'), findsOneWidget);
    expect(find.text('遅刻 1人'), findsOneWidget);
    final sheet = find.byType(BottomSheet);
    expect(find.descendant(of: sheet, matching: find.text('第3試合から参加')),
        findsOneWidget);
    expect(find.text('一時休み 1人'), findsOneWidget);
    expect(find.text('早退 1人'), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('普通')), findsNothing);
    expect(find.descendant(of: sheet, matching: find.text('欠席')), findsNothing);

    // 対象者の既存メニューから設定を直せる。
    await tester.tap(find.descendant(of: sheet, matching: find.text('遅野')));
    await tester.pumpAndSettle();
    expect(find.text('メンバー情報を編集'), findsOneWidget);
    expect(find.text('第3試合から参加'), findsWidgets);
  });

  testWidgets('the status button does not make the header taller',
      (tester) async {
    Future<double> headerHeight(Widget? trailing) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: AppSectionHeader(
              title: '本日の参加メンバー',
              subtitle: '計4名 (男2 女2)',
              titleTrailing: trailing,
            ),
          ),
        ),
      ));
      return tester.getSize(find.byType(AppSectionHeader)).height;
    }

    final plain = await headerHeight(null);
    final withButton = await headerHeight(IconButton(
      onPressed: () {},
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 24),
      iconSize: 20,
      icon:
          const Badge(label: Text('3'), child: Icon(Icons.fact_check_outlined)),
    ));
    expect(withButton, plain);
  });
}
