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
    24,
    (i) => Player(
      id: '$i',
      name: i % 3 == 0 ? '長谷川・アレクサンダー$i' : '佐藤$i',
      yomigana: '',
      gender: i.isEven ? Gender.male : Gender.female,
    ),
  );
  Session sessionWith(int courts, {int index = 1}) => Session(
        index,
        List.generate(
          courts,
          (i) => Game(
            MatchType.fixedDoubles,
            Team(players[4 * i], players[4 * i + 1]),
            Team(players[4 * i + 2], players[4 * i + 3]),
          ),
        ),
      );

  Future<void> showCourts(
    WidgetTester tester, {
    required Session session,
    List<Session>? history,
    required Size area,
    double textScale = 1,
    double scale = 1,
    double extraScreenHeight = 100,
  }) async {
    final sessions = history ?? [session];
    final screen = Size(area.width, area.height + extraScreenHeight);
    await tester.binding.setSurfaceSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            size: screen,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: area.width,
              height: area.height,
              child: SingleChildScrollView(
                child: GamesArea(
                  session: session,
                  allSessions: sessions,
                  pool: PlayerStatsCalculator()
                      .buildPool(allPlayers: players, sessions: sessions),
                  scale: scale,
                  screenWidth: area.width,
                  availableHeight: area.height,
                  onPlayerTap: (_) {},
                  onPlayerLongPress: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final cards = find.byType(GameCard);
  GameCard firstCard(WidgetTester tester) =>
      tester.widget<GameCard>(cards.first);

  // スマホ縦・スマホ横・タブレット縦・タブレット横・PC の、コートを並べる範囲。
  const areas = [
    Size(358, 380),
    Size(718, 120),
    Size(788, 880),
    Size(1148, 560),
    Size(1334, 500),
  ];
  for (final area in areas) {
    for (final courts in [1, 2, 3, 4, 6]) {
      testWidgets('$courts courts in $area: cards match the planned height',
          (tester) async {
        await showCourts(tester, session: sessionWith(courts), area: area);

        final metrics = firstCard(tester).metrics;
        for (var i = 0; i < courts; i++) {
          expect(tester.getSize(cards.at(i)).height,
              moreOrLessEquals(metrics.cardHeight, epsilon: 1));
          expect(tester.getRect(cards.at(i)).right,
              lessThanOrEqualTo(area.width + 0.5));
        }
        final scrolled = metrics.nameSize < CourtLayout.minNameSize - 0.01 ||
            (metrics.singleColumn &&
                tester.getRect(cards.last).bottom > area.height);
        if (!scrolled) {
          expect(tester.getRect(cards.last).bottom,
              lessThanOrEqualTo(area.height + 0.5));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  test('name width counts half-width characters as narrower', () {
    expect(CourtLayout.nameWidthUnits('佐藤'), 2);
    expect(CourtLayout.nameWidthUnits('鈴木 健太'), moreOrLessEquals(4.6));
    expect(CourtLayout.nameWidthUnits('Ken'), moreOrLessEquals(1.8));
    expect(CourtLayout.nameLengthFor(['佐藤', '高橋']), 2);
    expect(CourtLayout.nameLengthFor(['佐藤', '佐々木']), 3);
    expect(CourtLayout.nameLengthFor(['林', 'A']), CourtLayout.minNameLength);
    expect(
        CourtLayout.nameLengthFor(['長谷川・アレクサンダー']), CourtLayout.maxNameLength);
  });

  testWidgets('short names are drawn larger when the width limits the size',
      (tester) async {
    Session sessionNamed(String prefix) => Session(1, [
          for (var c = 0; c < 2; c++)
            Game(
              MatchType.fixedDoubles,
              Team(
                  Player(
                      id: '${c}a',
                      name: '$prefix${c}a',
                      yomigana: '',
                      gender: Gender.male),
                  Player(
                      id: '${c}b',
                      name: '$prefix${c}b',
                      yomigana: '',
                      gender: Gender.female)),
              Team(
                  Player(
                      id: '${c}c',
                      name: '$prefix${c}c',
                      yomigana: '',
                      gender: Gender.male),
                  Player(
                      id: '${c}d',
                      name: '$prefix${c}d',
                      yomigana: '',
                      gender: Gender.female)),
            ),
        ]);
    // 2面のスマホ縦は幅で名前の大きさが決まる。
    await showCourts(tester,
        session: sessionNamed('佐藤佐'), area: const Size(358, 600));
    final long = firstCard(tester).metrics.nameSize;
    await showCourts(tester,
        session: sessionNamed(''), area: const Size(358, 600));
    final short = firstCard(tester).metrics.nameSize;
    expect(short, greaterThan(long * 1.3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('names grow with the room available', (tester) async {
    final session = sessionWith(3);
    await showCourts(tester, session: session, area: const Size(788, 400));
    final small = firstCard(tester).nameFontSize;
    await showCourts(tester, session: session, area: const Size(788, 880));
    final large = firstCard(tester).nameFontSize;
    expect(large, greaterThan(small * 1.5));
    expect(firstCard(tester).singleColumn, isTrue);
  });

  testWidgets('wide screens place courts side by side when names get larger',
      (tester) async {
    await showCourts(tester,
        session: sessionWith(4), area: const Size(1334, 500));
    expect(
        tester.getTopLeft(cards.at(0)).dy, tester.getTopLeft(cards.at(1)).dy);
    expect(firstCard(tester).singleColumn, isFalse);
  });

  testWidgets('phone portrait shows three courts without scrolling',
      (tester) async {
    await showCourts(tester,
        session: sessionWith(3), area: const Size(358, 380));
    expect(tester.getRect(cards.last).bottom, lessThanOrEqualTo(380));
    expect(firstCard(tester).metrics.nameSize,
        greaterThanOrEqualTo(CourtLayout.minNameSize));
  });

  testWidgets('enlarged system text keeps the same on-screen name size',
      (tester) async {
    final session = sessionWith(2);
    await showCourts(tester, session: session, area: const Size(788, 600));
    final normal = firstCard(tester).metrics.nameSize;
    final shortName = find.text(players[1].name);
    final normalHeight = tester.getSize(shortName).height;
    await showCourts(tester,
        session: session, area: const Size(788, 600), textScale: 1.5);
    expect(firstCard(tester).metrics.nameSize, moreOrLessEquals(normal));
    expect(tester.getSize(shortName).height,
        moreOrLessEquals(normalHeight, epsilon: 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a known height, courts use the standard size',
      (tester) async {
    final session = sessionWith(3);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: GamesArea(
            session: session,
            pool: PlayerStatsCalculator()
                .buildPool(allPlayers: players, sessions: [session]),
            scale: 1,
            screenWidth: 390,
            onPlayerTap: (_) {},
            onPlayerLongPress: (_) {},
          ),
        ),
      ),
    ));
    expect(firstCard(tester).metrics.nameSize,
        lessThanOrEqualTo(CourtLayout.unboundedNameSize));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pair and four-player counts include this match', (tester) async {
    final first = sessionWith(2);
    // 2試合目: 第1コートは同じ4人・同じペア、第2コートは左ペアだけ同じ。
    final second = Session(2, [
      first.games[0],
      Game(
        MatchType.fixedDoubles,
        Team(players[4], players[5]),
        Team(players[8], players[9]),
      ),
    ]);
    const pairTip = 'このペアで組んだ回数（この試合を含む）';
    const groupTip = '同じ4人で試合をした回数（この試合を含む）';
    String countIn(Finder tooltip) => tester
        .widget<Text>(find.descendant(of: tooltip, matching: find.byType(Text)))
        .data!;

    // 縦向きで高さが足りないときは、2回目以上だけをペアの右上に出す。
    // （画面は縦向きのまま、コートに使える高さだけを狭くする）
    await showCourts(tester,
        session: second,
        history: [first, second],
        area: const Size(358, 200),
        extraScreenHeight: 400);
    expect(firstCard(tester).metrics.pairInfo, PairInfoPlacement.corner);
    final pairs = find.byTooltip(pairTip);
    expect([for (var i = 0; i < 3; i++) countIn(pairs.at(i))],
        ['2回目', '2回目', '2回目']);
    expect(pairs, findsNWidgets(3));
    // 同じ4人の試合は、2回目以上のコートだけ見出しに出す。
    final groups = find.byTooltip(groupTip);
    expect(groups, findsOneWidget);
    expect(countIn(groups), '同じ4人 2回目');

    // 縦向きでも高さに余裕があり、名前を大きくできるときは名前の下に出す。
    await showCourts(tester,
        session: second, history: [first, second], area: const Size(358, 600));
    expect(firstCard(tester).metrics.pairInfo, PairInfoPlacement.below);

    // 横向きは、1回目も含めてペアの名前の下に出す。
    await showCourts(tester,
        session: second, history: [first, second], area: const Size(1148, 560));
    expect([for (var i = 0; i < 4; i++) countIn(find.byTooltip(pairTip).at(i))],
        ['ペア 2回目', 'ペア 2回目', 'ペア 2回目', 'ペア 1回目']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('landscape shows the pair count under each team', (tester) async {
    final session = sessionWith(2);
    await showCourts(tester, session: session, area: const Size(1148, 560));
    expect(firstCard(tester).metrics.pairInfo, PairInfoPlacement.below);
    final badge = find.byTooltip('このペアで組んだ回数（この試合を含む）').first;
    final name = find.text(players[1].name);
    expect(tester.getRect(badge).top, greaterThan(tester.getRect(name).bottom));
  });
}
