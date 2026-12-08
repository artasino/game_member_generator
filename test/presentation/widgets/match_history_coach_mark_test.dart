import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/infrastructure/persistence/app_repositories.dart';
import 'package:game_member_generator/infrastructure/persistence/repository_provider_web.dart';
import 'package:game_member_generator/presentation/di/app_scope.dart';
import 'package:game_member_generator/presentation/screens/match_history_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _guideTitle = 'はじめての操作ガイド';

final _players = List.generate(
  4,
  (i) => Player(id: 'p$i', name: '選手$i', yomigana: '', gender: Gender.male),
);

Future<AppRepositories> _repositories({required bool withSession}) async {
  SharedPreferences.setMockInitialValues({});
  final repositories = await createRepositories();
  await repositories.playerRepository.addAll(_players);
  if (withSession) {
    await repositories.sessionRepository.add(Session(1, [
      Game(MatchType.maleDoubles, Team(_players[0], _players[1]),
          Team(_players[2], _players[3])),
    ]));
  }
  return repositories;
}

/// 下のタブと同じく IndexedStack で試合画面を裏に置く。
Future<ValueNotifier<int>> _pumpTabs(
    WidgetTester tester, AppRepositories repositories) async {
  final tab = ValueNotifier(0);
  addTearDown(tab.dispose);
  await tester.pumpWidget(
    AppScope(
      repositories: repositories,
      child: MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: tab,
          builder: (context, index, _) => IndexedStack(
            index: index,
            children: const [
              Scaffold(body: Text('メンバー画面')),
              MatchHistoryScreen(),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tab;
}

void main() {
  testWidgets('swap guide waits until the match screen is opened',
      (tester) async {
    final tab = await _pumpTabs(tester, await _repositories(withSession: true));
    expect(find.text(_guideTitle), findsNothing);

    tab.value = 1;
    await tester.pumpAndSettle();
    expect(find.text(_guideTitle), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('coach_mark_swap_mode_v1_shown'), isTrue);
  });

  testWidgets('swap guide is not shown before the first match exists',
      (tester) async {
    final tab =
        await _pumpTabs(tester, await _repositories(withSession: false));
    tab.value = 1;
    await tester.pumpAndSettle();

    expect(find.text('最初の試合を作成'), findsOneWidget);
    expect(find.text(_guideTitle), findsNothing);
  });
}
