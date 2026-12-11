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
import 'package:game_member_generator/presentation/screens/match_history_screen.dart';
import 'package:game_member_generator/presentation/widgets/match_history_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'round actions appear below the resting players on a small screen',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues(
        {'coach_mark_swap_mode_v1_shown': true});
    final repositories = await createRepositories();
    final players = List.generate(
      5,
      (i) => Player(id: 'p$i', name: '選手$i', yomigana: '', gender: Gender.male),
    );
    await repositories.playerRepository.addAll(players);
    for (final round in [1, 2, 3]) {
      await repositories.sessionRepository.add(
        Session(
          round,
          [
            Game(MatchType.maleDoubles, Team(players[0], players[1]),
                Team(players[2], players[3]))
          ],
          restingPlayers: [players.last],
        ),
      );
    }
    await tester.pumpWidget(
      AppScope(
        repositories: repositories,
        child: const MaterialApp(home: MatchHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final latest = find.text('最新の試合へ');
    expect(latest, findsNothing);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('前の試合'));
      await tester.pumpAndSettle();
    }
    expect(find.text('第1試合'), findsOneWidget);
    expect(latest.hitTestable(), findsOneWidget);
    await tester.tap(latest);
    await tester.pumpAndSettle();
    expect(find.text('第3試合'), findsOneWidget);
    expect(latest, findsNothing);

    final next = find.widgetWithText(FilledButton, '次の試合');
    expect(next.hitTestable(), findsOneWidget);
    expect(find.text('この試合を作り直す'), findsNothing);
    final shortRecreate = find.widgetWithText(TextButton, '作り直す');
    expect(shortRecreate.hitTestable(), findsOneWidget);
    expect(tester.getCenter(shortRecreate).dy, tester.getCenter(next).dy);
    expect(find.byTooltip('この試合を作り直す').hitTestable(), findsOneWidget);
    expect(
        tester.getTopLeft(next).dy,
        greaterThanOrEqualTo(
            tester.getBottomLeft(find.byType(RestingContainer)).dy));
    final card = find.byType(GameCard).first;
    final initialTop = tester.getTopLeft(card).dy;
    expect(find.text('選手を入れ替える'), findsNothing);
    await tester.tap(find.byTooltip('試合メニュー'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('選手を入れ替える'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '選手0'));
    await tester.pumpAndSettle();
    expect(find.text('選手0さんの交代相手をタップ'), findsOneWidget);
    expect(tester.getTopLeft(card).dy, initialTop);
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('選手0'));
    await tester.pumpAndSettle();
    expect(find.text('選手0さんの交代相手をタップ'), findsOneWidget);
    expect(tester.getTopLeft(card).dy, initialTop);
    await tester.tap(find.text('キャンセル'));
    tester.view.physicalSize = const Size(600, 568);
    await tester.pumpAndSettle();
    final recreate = find.text('この試合を作り直す');
    expect(recreate.hitTestable(), findsOneWidget);
    expect(tester.getCenter(recreate).dy, tester.getCenter(next).dy);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting a session happens at once and can be undone',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'coach_mark_swap_mode_v1_shown': true});
    final repositories = await createRepositories();
    final players = List.generate(
      4,
      (i) => Player(id: 'p$i', name: '選手$i', yomigana: '', gender: Gender.male),
    );
    await repositories.playerRepository.addAll(players);
    for (final round in [1, 2]) {
      await repositories.sessionRepository.add(
        Session(round, [
          Game(MatchType.maleDoubles, Team(players[0], players[1]),
              Team(players[2], players[3]))
        ]),
      );
    }
    await tester.pumpWidget(
      AppScope(
        repositories: repositories,
        child: const MaterialApp(home: MatchHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('第2試合'), findsOneWidget);
    expect(find.byTooltip('元に戻す'), findsOneWidget);

    await tester.tap(find.byTooltip('試合メニュー'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('この試合を削除'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('第2試合を削除しました'), findsOneWidget);
    expect(find.text('第1試合'), findsOneWidget);
    expect(await repositories.sessionRepository.getAll(), hasLength(1));

    await tester.tap(find.widgetWithText(SnackBarAction, '元に戻す'));
    await tester.pumpAndSettle();

    expect(find.text('第2試合'), findsOneWidget);
    expect(await repositories.sessionRepository.getAll(), hasLength(2));
  });

  testWidgets('試合を削除した通知は、しばらくすると消えて画面をふさがない', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'coach_mark_swap_mode_v1_shown': true});
    final repositories = await createRepositories();
    final players = List.generate(
      4,
      (i) => Player(id: 'p$i', name: '選手$i', yomigana: '', gender: Gender.male),
    );
    await repositories.playerRepository.addAll(players);
    for (final round in [1, 2]) {
      await repositories.sessionRepository.add(
        Session(round, [
          Game(MatchType.maleDoubles, Team(players[0], players[1]),
              Team(players[2], players[3]))
        ]),
      );
    }
    await tester.pumpWidget(
      AppScope(
        repositories: repositories,
        child: const MaterialApp(home: MatchHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('試合メニュー'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('この試合を削除'));
    await tester.pumpAndSettle();
    expect(find.text('第2試合を削除しました'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('第2試合を削除しました'), findsNothing);
  });
}
