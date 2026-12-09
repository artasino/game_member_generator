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
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues(
        {'coach_mark_swap_mode_v1_shown': true});
    final repositories = await createRepositories();
    Player p(String id, Gender g) =>
        Player(id: id, name: id, yomigana: '', gender: g);
    final m = [for (var i = 0; i < 4; i++) p('男$i', Gender.male)];
    final w = p('女0', Gender.female);
    await repositories.playerRepository.addAll([...m, w]);
    await repositories.sessionRepository.add(Session(
      1,
      [Game(MatchType.maleDoubles, Team(m[0], m[1]), Team(m[2], m[3]))],
      restingPlayers: [w],
    ));
    await tester.pumpWidget(AppScope(
      repositories: repositories,
      child: const MaterialApp(home: MatchHistoryScreen()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('swapping in a player of the other gender tells the new type',
      (tester) async {
    await pumpScreen(tester);
    await tester.longPress(find.text('男0').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('女0').last);
    await tester.pumpAndSettle();

    expect(find.text('第1コートが男女問わずダブルスに変わりました'), findsOneWidget);
  });

  testWidgets('swapping players of the same gender shows no notice',
      (tester) async {
    await pumpScreen(tester);
    await tester.longPress(find.text('男0').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('男2').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('に変わりました'), findsNothing);
  });
}
