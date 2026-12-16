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
      'full-screen board hides the bars, shows larger names and the resting players',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues(
        {'coach_mark_swap_mode_v1_shown': true});
    final repositories = await createRepositories();
    final players = List.generate(
      14,
      (i) => Player(
          id: 'p$i',
          name: '選手$i',
          yomigana: '',
          gender: i.isEven ? Gender.male : Gender.female),
    );
    await repositories.playerRepository.addAll(players);
    await repositories.sessionRepository.add(
      Session(
        1,
        [
          for (var c = 0; c < 3; c++)
            Game(
                MatchType.fixedDoubles,
                Team(players[4 * c], players[4 * c + 1]),
                Team(players[4 * c + 2], players[4 * c + 3])),
        ],
        restingPlayers: players.sublist(12),
      ),
    );
    await tester.pumpWidget(
      AppScope(
        repositories: repositories,
        child: const MaterialApp(home: MatchHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    double nameSize() =>
        tester.widget<GameCard>(find.byType(GameCard).first).metrics.nameSize;
    final normal = nameSize();

    await tester.tap(find.byTooltip('全画面で表示'));
    await tester.pumpAndSettle();

    expect(find.text('第1試合'), findsOneWidget);
    // 休憩中の人は、全画面でも下に並べる。
    expect(find.byType(RestingContainer), findsOneWidget);
    expect(find.text('選手12'), findsOneWidget);
    // 休憩の人は2行まで折り返して全員を出す。
    for (var i = 12; i < players.length; i++) {
      expect(find.text('選手$i').hitTestable(), findsOneWidget);
    }
    expect(find.byType(RestingOverflowChip).hitTestable(), findsNothing);
    expect(find.text('次の試合'), findsNothing);
    expect(find.byType(GameCard), findsNWidgets(3));
    // 帯・ボタン・ペアの回数を外した分、名前が大きくなる。
    // （試合画面も休憩の欄とボタンを1段にまとめたので、差は小さい）
    expect(nameSize(), greaterThan(normal));
    final lastCard = find.byType(GameCard).last;
    expect(tester.getBottomLeft(lastCard).dy, lessThanOrEqualTo(600));

    await tester.tap(find.byTooltip('全画面を閉じる'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('全画面で表示'), findsOneWidget);
    expect(find.byType(RestingContainer), findsOneWidget);
  });

  testWidgets('スマホの試合ボードでも、休憩の9人を2行で全員出す', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 860);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues(
        {'coach_mark_swap_mode_v1_shown': true});
    final repositories = await createRepositories();
    const names = [
      '佐藤', '鈴木', '高橋', '田中', '伊藤', '渡辺', '山本', '中村', '小林', //
      '加藤', '吉田', '山田', '佐々木', '山口', '松本', '井上', '木村', '林',
      '清水', '山崎', '森',
    ];
    final players = [
      for (final (i, name) in names.indexed)
        Player(
          id: 'p$i',
          name: name,
          yomigana: '',
          gender: i < 11 ? Gender.male : Gender.female,
        ),
    ];
    await repositories.playerRepository.addAll(players);
    await repositories.sessionRepository.add(
      Session(
        1,
        [
          for (var c = 0; c < 3; c++)
            Game(
                MatchType.mixedDoubles,
                Team(players[4 * c], players[4 * c + 1]),
                Team(players[4 * c + 2], players[4 * c + 3])),
        ],
        restingPlayers: players.sublist(12),
      ),
    );
    await tester.pumpWidget(
      AppScope(
        repositories: repositories,
        child: const MaterialApp(home: MatchHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全画面で表示'));
    await tester.pumpAndSettle();

    for (final player in players.sublist(12)) {
      expect(find.text(player.name).hitTestable(), findsOneWidget,
          reason: player.name);
    }
    expect(find.byType(RestingOverflowChip).hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
