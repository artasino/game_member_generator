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
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<bool>(
                  context: context,
                  builder: (context) => MatchAlternativesDialog(
                    normal: _preview(
                        List.generate(
                          3,
                          (i) => _game('通常${i + 1}', MatchType.maleDoubles),
                        ),
                        withPriorMatch: true),
                    alternative: _preview(List.generate(
                      3,
                      (i) => _game('別案${i + 1}', MatchType.mixedDoubles),
                    )),
                    additionalRests: const [(name: '田中', rounds: 2)],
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
      expect(find.text('この案で連続休みが増える人'), findsOneWidget);
      final restName = find.text('田中さん');
      expect(previewRect.contains(tester.getCenter(restName)), isTrue);
      expect(find.text('2回連続'), findsOneWidget);
      if (size.height == 320) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -80));
        await tester.pumpAndSettle();
      }
      expect(find.text('XD'), findsWidgets);
      final firstName = find.text('別案1A');
      expect(firstName, findsOneWidget);
      expect(tester.widget<Text>(firstName).style?.fontSize,
          size.height == 1024 ? 26 : 20);
      expect(find.textContaining(RegExp(r'^出場 .*回$')), findsNothing);

      await tester.ensureVisible(find.text('別案3A'));
      await tester.pumpAndSettle();
      expect(previewRect.contains(tester.getCenter(find.text('別案3A'))), isTrue);

      if (!acceptAlternative) {
        await tester.tap(find.text('連続休みを抑える案'));
        await tester.pumpAndSettle();
        expect(find.text('田中さん'), findsNothing);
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
