import 'package:flutter/material.dart';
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
    await repositories.sessionRepository.add(
      Session(
        1,
        [
          Game(MatchType.maleDoubles, Team(players[0], players[1]),
              Team(players[2], players[3]))
        ],
        restingPlayers: [players.last],
      ),
    );
    await tester.pumpWidget(
      AppScope(
        repositories: repositories,
        child: const MaterialApp(home: MatchHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final next = find.widgetWithText(FilledButton, '次の試合');
    expect(next.hitTestable(), findsOneWidget);
    expect(find.byTooltip('このセッションを再作成').hitTestable(), findsOneWidget);
    expect(
        tester.getTopLeft(next).dy,
        greaterThanOrEqualTo(
            tester.getBottomLeft(find.byType(RestingContainer)).dy));
    expect(tester.takeException(), isNull);
  });
}
