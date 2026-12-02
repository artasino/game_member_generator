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

      expect(find.text('どちらの出場案を選びますか？'), findsOneWidget);
      final previewRect = tester.getRect(find.byType(TabBarView));
      if (size.height == 1024) {
        expect(previewRect.height, greaterThan(size.height / 2));
      }
      expect(previewRect.height, greaterThan(0));
      expect(find.textContaining('田中さん（2回連続休み）'), findsOneWidget);
      expect(find.text('通常1A').hitTestable(at: Alignment.center), findsNothing);
      expect(find.text('通常1A'), findsOneWidget);
      expect(find.text('MD'), findsWidgets);
      expect(find.text('出場 2回'), findsNWidgets(4));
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

      await tester.tap(find.text('顔ぶれを変える案'));
      await tester.pumpAndSettle();
      expect(find.text('XD'), findsWidgets);
      expect(find.text('別案1A'), findsOneWidget);
      expect(find.text('出場 2回'), findsNothing);
      expect(find.text('出場 1回'), findsNWidgets(12));
      expect(
          tester
              .widgetList<TeamColumn>(find.byType(TeamColumn))
              .first
              .pairCount,
          1);
      expect(find.textContaining('田中さん（2回連続休み）'), findsOneWidget);
      await tester.ensureVisible(find.text('別案3A'));
      await tester.pumpAndSettle();
      final viewport = find.ancestor(
        of: find.text('別案3A'),
        matching: find.byType(SingleChildScrollView),
      );
      expect(
          tester
              .getRect(viewport)
              .contains(tester.getCenter(find.text('別案3A'))),
          isTrue);
      expect(tester.takeException(), isNull);

      final choiceButton =
          find.text(acceptAlternative ? '顔ぶれを変える' : '連続休みを抑える');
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
