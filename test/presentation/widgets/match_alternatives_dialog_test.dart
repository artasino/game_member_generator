import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/services/player_stats_calculator.dart';
import 'package:game_member_generator/presentation/notifiers/session_notifier.dart';
import 'package:game_member_generator/presentation/widgets/match_history_widgets.dart';
import 'package:game_member_generator/presentation/widgets/match_alternatives_dialog.dart';

void main() {
  for (final (size, acceptAlternative) in [
    (const Size(320, 568), false),
    (const Size(768, 1024), true),
    (const Size(568, 320), true),
  ]) {
    testWidgets(
        'shows both court assignments at $size and returns choice $acceptAlternative',
        (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final normalGames = List.generate(
        3,
        (i) => _game('通常${i + 1}', MatchType.maleDoubles),
      );
      final previousGame = normalGames.first;
      final alternativeGames = [
        Game(
          MatchType.fixedDoubles,
          Team(
              const Player(
                  id: 'new', name: '別案1B', yomigana: '', gender: Gender.female),
              previousGame.teamA.player2),
          previousGame.teamB,
        ),
        ...normalGames.skip(1),
      ];
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<bool>(
                  context: context,
                  builder: (context) => MatchAlternativesDialog(
                    normal: _preview(normalGames, withPriorMatch: true),
                    alternative: _preview(alternativeGames),
                    additionalRests: [
                      (
                        playerId: previousGame.teamA.player1.id,
                        name: '通常1A',
                        rounds: 2
                      ),
                    ],
                  ),
                );
              },
              child: const Text('生成'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('生成'));
      await tester.pumpAndSettle();

      expect(find.text('出場案を選ぶ'), findsOneWidget);
      final previewRect = tester.getRect(find.byType(TabBarView));
      if (size.height == 1024) {
        expect(previewRect.height, greaterThan(size.height / 2));
      }
      expect(previewRect.height, greaterThan(0));
      expect(find.text('出場に変わる'), findsOneWidget);
      expect(find.text('別案1Bさん'), findsOneWidget);
      expect(find.text('休憩に変わる'), findsOneWidget);
      final restName = find.text('通常1Aさん');
      expect(restName, findsOneWidget);
      expect(previewRect.contains(tester.getCenter(restName)), isTrue);
      expect(find.text('2回連続'), findsOneWidget);
      if (size.height == 320) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -160));
        await tester.pumpAndSettle();
      }
      expect(find.text('FD'), findsWidgets);
      final firstName = find.text('別案1B');
      expect(firstName, findsOneWidget);
      expect(tester.widget<Text>(firstName).style?.fontSize,
          size.height == 1024 ? 26 : 20);
      expect(find.textContaining(RegExp(r'^出場 .*回$')), findsNothing);

      await tester.ensureVisible(find.text('通常3A'));
      await tester.pumpAndSettle();
      expect(previewRect.contains(tester.getCenter(find.text('通常3A'))), isTrue);

      if (!acceptAlternative) {
        await tester.tap(find.text('連続休みを抑える案'));
        await tester.pumpAndSettle();
        expect(find.text('通常1Aさん'), findsNothing);
        expect(find.text('通常1A'), findsOneWidget);
        expect(find.text('MD'), findsWidgets);
        expect(find.textContaining(RegExp(r'^出場 .*回$')), findsNothing);
        expect(
            tester
                .widgetList<TeamColumn>(find.byType(TeamColumn))
                .first
                .pairCount,
            2);
        expect(
            tester
                .widgetList<GameCard>(find.byType(GameCard))
                .first
                .fourPlayerCount,
            2);
      }

      expect(tester.takeException(), isNull);
      final choiceButton = find.text('表示中の案で試合を作る');
      expect(choiceButton.hitTestable(), findsOneWidget);
      await tester.tap(choiceButton);
      await tester.pumpAndSettle();
      expect(result, acceptAlternative);
    });
  }

  testWidgets('reports a changed pair even when the roster is the same',
      (tester) async {
    final normal = _game('通常', MatchType.maleDoubles);
    final rearranged =
        normal.swapPlayers(normal.teamA.player2, normal.teamB.player1);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MatchAlternativesDialog(
          normal: _preview([normal]),
          alternative: _preview([rearranged]),
          additionalRests: const [],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('出場メンバーは同じで、ペアが変わります'), findsOneWidget);
    expect(find.text('出場に変わる'), findsNothing);
    expect(find.text('休憩に変わる'), findsNothing);
  });
}

Game _game(String prefix, MatchType type) {
  Player member(String suffix, Gender gender) => Player(
      id: '$prefix$suffix',
      name: '$prefix$suffix',
      yomigana: '',
      gender: gender);
  final partnerGender =
      type == MatchType.mixedDoubles ? Gender.female : Gender.male;
  return Game(
    type,
    Team(member('A', Gender.male), member('B', partnerGender)),
    Team(member('C', Gender.male), member('D', partnerGender)),
  );
}

MatchPreview _preview(List<Game> games, {bool withPriorMatch = false}) {
  final history = [
    if (withPriorMatch) Session(1, [games.first]),
    Session(2, games),
  ];
  final players = [
    for (final game in games) ...[
      game.teamA.player1,
      game.teamA.player2,
      game.teamB.player1,
      game.teamB.player2,
    ],
  ];
  return (
    history: history,
    pool: PlayerStatsCalculator()
        .buildPool(allPlayers: players, sessions: history),
  );
}
