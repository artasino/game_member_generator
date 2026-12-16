import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';
import 'package:game_member_generator/presentation/widgets/match_history_widgets.dart';

void main() {
  final players = List.generate(
    12,
    (i) => Player(
      id: 'p$i',
      name: '選手$i',
      yomigana: '',
      gender: i.isEven ? Gender.male : Gender.female,
    ),
  );

  Future<List<String>> pumpResting(
    WidgetTester tester, {
    required double width,
    required int restingCount,
    int maxLines = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final session = Session(
      1,
      [
        Game(MatchType.mixedDoubles, Team(players[0], players[1]),
            Team(players[2], players[3])),
      ],
      restingPlayers: players.sublist(4, 4 + restingCount),
    );
    final tapped = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: RestingContainer(
            session: session,
            pool: PlayerStatsCalculator()
                .buildPool(allPlayers: players, sessions: [session]),
            scale: 1,
            maxWidth: width,
            onPlayerTap: (p) => tapped.add(p.name),
            onPlayerLongPress: (_) {},
            maxLines: maxLines,
            framed: maxLines == 1,
          ),
        ),
      ),
    ));
    return tapped;
  }

  testWidgets('shows every resting player when they fit', (tester) async {
    await pumpResting(tester, width: 600, restingCount: 4);

    expect(find.text('休憩 (4名)'), findsOneWidget);
    for (final p in players.sublist(4, 8)) {
      expect(find.text(p.name).hitTestable(), findsOneWidget);
    }
    expect(find.byType(RestingOverflowChip).hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps one row and lists hidden players behind the more chip',
      (tester) async {
    final tapped = await pumpResting(tester, width: 320, restingCount: 8);
    final rowHeight = tester.getSize(find.byType(RestingOverflowRow)).height;
    final chipHeight = tester.getSize(find.byType(RestingChip).first).height;
    expect(rowHeight, chipHeight);

    final shown = players
        .sublist(4, 12)
        .where((p) => find.text(p.name).hitTestable().evaluate().isNotEmpty)
        .length;
    expect(shown, inInclusiveRange(1, 7));
    final more = find.text('＋${8 - shown}名');
    expect(more.hitTestable(), findsOneWidget);
    expect(
      tester.getRect(more).right,
      lessThanOrEqualTo(320),
    );

    await tester.tap(more);
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    for (final p in players.sublist(4, 12)) {
      expect(find.descendant(of: sheet, matching: find.text(p.name)),
          findsOneWidget);
    }

    final last = players.last.name;
    await tester.tap(find.descendant(of: sheet, matching: find.text(last)));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tapped, [last]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ボタンの横の狭い欄では3行まで折り返して全員を出す', (tester) async {
    await pumpResting(tester, width: 280, restingCount: 8, maxLines: 3);

    expect(find.text('休憩 8名'), findsOneWidget);
    for (final p in players.sublist(4, 12)) {
      expect(find.text(p.name).hitTestable(), findsOneWidget);
    }
    expect(find.byType(RestingOverflowChip).hitTestable(), findsNothing);
    final chipHeight = tester.getSize(find.byType(RestingChip).first).height;
    final rowHeight = tester.getSize(find.byType(RestingOverflowRow)).height;
    expect(rowHeight, greaterThan(chipHeight));
    expect(rowHeight, lessThanOrEqualTo(chipHeight * 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('3行に入りきらない人は最後の行の「＋N名」にまとめる', (tester) async {
    await pumpResting(tester, width: 120, restingCount: 8, maxLines: 3);

    final shown = players
        .sublist(4, 12)
        .where((p) => find.text(p.name).hitTestable().evaluate().isNotEmpty)
        .length;
    expect(shown, lessThan(8));
    expect(find.text('＋${8 - shown}名').hitTestable(), findsOneWidget);
    final chipHeight = tester.getSize(find.byType(RestingChip).first).height;
    expect(tester.getSize(find.byType(RestingOverflowRow)).height,
        lessThanOrEqualTo(chipHeight * 3));
    expect(tester.takeException(), isNull);
  });
}
