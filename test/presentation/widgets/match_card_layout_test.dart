import 'package:flutter/material.dart';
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
  for (final (label, earlyDeparture, oneRoundRest, childcare) in [
    ('early departure', true, true, true),
    ('childcare', false, false, true),
    ('one-round rest', false, true, false),
  ]) {
    testWidgets('resting chip marks for $label', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RestingChip(
            player: Player(
              id: 'p1',
              name: '田中',
              yomigana: '',
              gender: Gender.male,
              isEarlyDeparture: earlyDeparture,
              isMustRest: oneRoundRest,
            ),
            isSelected: false,
            consecutiveRests: 2,
            isRestingByConstraint: childcare,
            onTap: () {},
            onLongPress: () {},
            scale: 1,
          ),
        ),
      ));

      expect(
          find.byTooltip('早退'), earlyDeparture ? findsOneWidget : findsNothing);
      expect(find.byIcon(Icons.exit_to_app),
          earlyDeparture ? findsOneWidget : findsNothing);
      expect(find.byIcon(Icons.child_care),
          childcare && !earlyDeparture ? findsOneWidget : findsNothing);
      expect(find.byIcon(Icons.coffee_outlined),
          oneRoundRest && !earlyDeparture ? findsOneWidget : findsNothing);
      expect(find.byIcon(Icons.bedtime),
          earlyDeparture ? findsNothing : findsOneWidget);
      expect(find.text('2'), earlyDeparture ? findsNothing : findsOneWidget);
    });
  }

  final players = List.generate(
    12,
    (i) => Player(
      id: '$i',
      name: i.isEven ? '長谷川・アレクサンダー$i' : '佐藤$i',
      yomigana: '',
      gender: Gender.male,
    ),
  );
  final session = Session(
    1,
    List.generate(
      3,
      (i) => Game(
        MatchType.maleDoubles,
        Team(players[4 * i], players[4 * i + 1]),
        Team(players[4 * i + 2], players[4 * i + 3]),
      ),
    ),
  );

  for (final width in [320.0, 390.0, 680.0, 820.0, 1000.0]) {
    testWidgets('match cards fit a viewport of width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 840);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      String? tappedPlayer;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GamesArea(
                session: session,
                allSessions: [session],
                pool: PlayerStatsCalculator().buildPool(
                  allPlayers: players,
                  sessions: [session],
                ),
                scale: 1,
                screenWidth: width - 32,
                onPlayerTap: (p) => tappedPlayer = p.id,
                onPlayerLongPress: (_) {},
              ),
            ),
          ),
        ),
      );

      final first = tester.getRect(find.byType(GameCard).at(0));
      final second = tester.getRect(find.byType(GameCard).at(1));
      if (width < 840) {
        expect(first.width, width - 32);
        expect(second.top, greaterThan(first.bottom));
      } else {
        expect(second.top, first.top);
        expect(second.left, greaterThan(first.right));
      }

      final name = find.text(players.first.name);
      expect(tester.widget<Text>(name).style?.fontWeight, FontWeight.w600);
      await tester.tap(name);
      expect(tappedPlayer, players.first.id);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('extra viewport height enlarges names without hiding court three',
      (tester) async {
    const width = 744.0;
    await tester.binding.setSurfaceSize(const Size(width, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final pool = PlayerStatsCalculator().buildPool(
      allPlayers: players,
      sessions: [session],
    );

    Future<void> showCards(double height,
            {double cardAreaWidth = width - 32}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: height,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GamesArea(
                    session: session,
                    allSessions: [session],
                    pool: pool,
                    scale: 1,
                    screenWidth: cardAreaWidth,
                    availableHeight: height,
                    onPlayerTap: (_) {},
                    onPlayerLongPress: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

    await showCards(390);
    final shortName = find.text(players[1].name);
    final originalNameHeight = tester.getRect(shortName).height;
    expect(tester.widget<Text>(shortName).style?.fontSize, 20);
    Wrap courtWrap() => tester.widget<Wrap>(find
        .ancestor(
          of: find.byType(GameCard).first,
          matching: find.byType(Wrap),
        )
        .first);
    expect(courtWrap().runSpacing, 8);

    await showCards(600, cardAreaWidth: 390);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(shortName).style?.fontSize, 26);

    await showCards(600);
    await tester.pumpAndSettle();
    final style = tester.widget<Text>(shortName).style!;
    expect(style.fontSize, 34);
    expect(courtWrap().runSpacing, 12);
    expect(style.fontWeight, FontWeight.w600);
    expect(tester.getRect(shortName).height, greaterThan(originalNameHeight));
    expect(tester.getRect(find.byType(GameCard).last).bottom, lessThan(600));
    expect(tester.takeException(), isNull);
  });
  testWidgets('three courts across adapt to height and respect text scaling',
      (tester) async {
    const size = Size(1133, 744);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final pool = PlayerStatsCalculator().buildPool(
      allPlayers: players,
      sessions: [session],
    );

    Future<void> display(double height, {double textScale = 1}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: SizedBox(
              height: height,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GamesArea(
                  session: session,
                  pool: pool,
                  scale: 1.25,
                  screenWidth: size.width - 32,
                  availableHeight: height,
                  onPlayerTap: (_) {},
                  onPlayerLongPress: (_) {},
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    final cards = find.byType(GameCard);
    final shortName = find.text(players[1].name);
    final longName = find.text(players.first.name);
    double fontSize() => tester.widget<Text>(shortName).style!.fontSize!;

    const compactHeight = 198.0;
    await display(compactHeight);
    final shortCard = tester.getRect(cards.first);
    final compactFontSize = fontSize();
    expect(tester.getRect(cards.last).top, shortCard.top);
    expect(tester.getRect(cards.last).bottom, lessThanOrEqualTo(compactHeight));
    expect(tester.widget<GameCard>(cards.first).verticalSpacing, lessThan(1));

    await display(300);
    expect(fontSize(), greaterThan(compactFontSize));
    expect(tester.getRect(cards.first).height, greaterThan(shortCard.height));
    expect(tester.getRect(cards.last).bottom, lessThanOrEqualTo(300));

    await display(300, textScale: 1.5);
    expect(tester.widget<GameCard>(cards.first).nameFontSize, isNull);
    expect(fontSize(), compactFontSize);
    expect(
      tester.getRect(longName).right,
      lessThan(tester.getRect(cards.first).right),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('four courts adapt to a wide, tall or short viewport',
      (tester) async {
    final extraPlayers = List.generate(
      4,
      (i) => Player(
          id: 'extra$i', name: '選手$i', yomigana: '', gender: Gender.male),
    );
    final fourCourts = session.copyWith(games: [
      ...session.games,
      Game(
        MatchType.maleDoubles,
        Team(extraPlayers[0], extraPlayers[1]),
        Team(extraPlayers[2], extraPlayers[3]),
      ),
    ]);
    final pool = PlayerStatsCalculator().buildPool(
      allPlayers: [...players, ...extraPlayers],
      sessions: [fourCourts],
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    Future<void> display(Size size, double height,
        {double textScale = 1}) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                  size: size, textScaler: TextScaler.linear(textScale)),
              child: SizedBox(
                height: height,
                child: SingleChildScrollView(
                  child: GamesArea(
                    session: fourCourts,
                    pool: pool,
                    scale: 1,
                    screenWidth: size.width,
                    availableHeight: height,
                    onPlayerTap: (_) {},
                    onPlayerLongPress: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final cards = find.byType(GameCard);
    GameCard firstCard() => tester.widget<GameCard>(cards.first);

    await display(const Size(710, 900), 440);
    expect(
        tester.getTopLeft(cards.at(0)).dy, tester.getTopLeft(cards.at(1)).dy);
    expect(tester.getBottomRight(cards.last).dy, lessThanOrEqualTo(440));
    expect(firstCard().scale, 1);

    await display(const Size(390, 900), 680);
    expect(firstCard().singleColumn, isTrue);
    expect(firstCard().scale, 1);
    expect(firstCard().nameFontSize, greaterThan(20));

    await display(const Size(390, 650), 520);
    expect(firstCard().scale, inExclusiveRange(0.85, 1));
    expect(firstCard().nameFontSize, greaterThanOrEqualTo(17));

    await display(const Size(390, 650), 380, textScale: 1.5);
    expect(firstCard().scale, 1);
    expect(firstCard().nameFontSize, 20);
    await tester.ensureVisible(cards.last);
    await tester.pumpAndSettle();
    expect(tester.getCenter(cards.last).dy, lessThan(380));
    expect(tester.takeException(), isNull);
  });
}
