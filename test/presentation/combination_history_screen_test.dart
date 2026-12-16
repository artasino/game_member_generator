import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/combination_history.dart';
import 'package:game_member_generator/presentation/screens/combination_history_screen.dart';
import 'package:game_member_generator/presentation/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

Player player(String name) =>
    Player(id: name, name: name, yomigana: name, gender: Gender.male);

Future<void> pumpRanking(
  WidgetTester tester,
  CombinationHistory history, {
  required Size size,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: Builder(builder: (context) {
      final light = AppTheme.light(context);
      final darkColors = ColorScheme.fromSeed(
        seedColor: light.colorScheme.primary,
        brightness: Brightness.dark,
      );
      // The app ships a light theme. Exercise the layout with dark roles too.
      final theme = brightness == Brightness.light
          ? light
          : light.copyWith(
              colorScheme: darkColors,
              scaffoldBackgroundColor: darkColors.surface,
              appBarTheme: light.appBarTheme.copyWith(
                backgroundColor: darkColors.primary,
                foregroundColor: darkColors.onPrimary,
                titleTextStyle: light.appBarTheme.titleTextStyle?.copyWith(
                  color: darkColors.onPrimary,
                ),
              ),
            );
      return Theme(
        data: theme,
        child: CombinationHistoryScreen(history: history),
      );
    }),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('long names and large text fit on a 320-pixel phone',
      (tester) async {
    final a = player('佐々木アレクサンダー太郎');
    final b = player('小野寺ジョナサン次郎');
    final c = player('C');
    final d = player('D');
    final history = CombinationHistory([
      Session(1, [Game(MatchType.maleDoubles, Team(a, b), Team(c, d))]),
    ], [
      a,
      b,
      c,
      d
    ]);
    await pumpRanking(
      tester,
      history,
      size: const Size(320, 720),
      textScale: 1.3,
    );

    expect(
        find.text('${a.name} ／ ${b.name}', findRichText: true), findsOneWidget);
    expect(find.text('1回'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('同じコート'));
    await tester.pumpAndSettle();
    expect(find.text('ペアと対戦相手の両方を含みます'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('選手別'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('選手を選ぶ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(a.name).last);
    await tester.pumpAndSettle();
    expect(find.text(b.name), findsOneWidget);
    expect(find.text('男性（3人）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('tablet tabs are legible in ${brightness.name} mode',
        (tester) async {
      final [a, b, c, d] = ['A', 'B', 'C', 'D'].map(player).toList();
      final history = CombinationHistory([
        Session(1, [Game(MatchType.maleDoubles, Team(a, b), Team(c, d))]),
      ], [
        a,
        b,
        c,
        d
      ]);
      await pumpRanking(
        tester,
        history,
        size: const Size(1024, 768),
        brightness: brightness,
      );

      final table = tester.getRect(find.byType(TabBarView));
      expect(table.left, greaterThan(100));
      expect(table.center.dx, closeTo(512, 1));

      final background = tester
          .element(find.byType(TabBar))
          .findAncestorWidgetOfExactType<Material>()!
          .color!;
      for (final label in ['ペア回数', '同じコート', '選手別']) {
        final textColor = tester
            .renderObject<RenderParagraph>(find.descendant(
              of: find.byType(TabBar),
              matching: find.text(label),
            ))
            .text
            .style!
            .color!;
        final foreground = Color.alphaBlend(textColor, background);
        final luminances = [
          foreground.computeLuminance(),
          background.computeLuminance(),
        ]..sort();
        final contrast = (luminances.last + 0.05) / (luminances.first + 0.05);
        expect(contrast, greaterThanOrEqualTo(4.5), reason: label);
      }

      await tester.tap(find.text('同じコート'));
      await tester.pumpAndSettle();
      expect(find.text('A ／ D', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows teammates, opponents and zero counts', (tester) async {
    final [a, b, c, d, e] = ['A', 'B', 'C', 'D', 'E'].map(player).toList();
    final history = CombinationHistory([
      Session(1, [Game(MatchType.maleDoubles, Team(a, b), Team(c, d))]),
      Session(2, [Game(MatchType.maleDoubles, Team(c, a), Team(b, d))]),
    ], [
      a,
      b,
      c,
      d,
      e.copyWith(gender: Gender.female, yomigana: "えー")
    ]);
    await tester.pumpWidget(
      MaterialApp(home: CombinationHistoryScreen(history: history)),
    );

    expect(find.text('A ／ B'), findsOneWidget);
    expect(find.text('A ／ D'), findsNothing);
    await tester.tap(find.text('同じコート'));
    await tester.pumpAndSettle();
    expect(find.text('A ／ D'), findsOneWidget);

    await tester.tap(find.text('選手別'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('選手を選ぶ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A').last);
    await tester.pumpAndSettle();
    expect(find.text('男性（3人）'), findsOneWidget);
    expect(find.text('女性（1人）'), findsOneWidget);
    expect(find.text('1回'), findsNWidgets(2));
    expect(find.text('2回'), findsNWidgets(3));
    expect(find.text('0回'), findsNWidgets(3));
    await tester.enterText(find.byType(TextField), 'えー');
    await tester.pumpAndSettle();
    expect(find.text('E'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Z');
    await tester.pumpAndSettle();
    expect(find.text('条件に一致する相手がいません'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('男性（3人）'), findsOneWidget);
  });

  testWidgets('選手別は、選んだ人と同じ性別の相手を先に並べる', (tester) async {
    final man = player('A');
    final woman = player('B').copyWith(gender: Gender.female);
    final others = [
      player('C'),
      player('D').copyWith(gender: Gender.female),
    ];
    final history = CombinationHistory([
      Session(1, [
        Game(MatchType.mixedDoubles, Team(man, woman),
            Team(others[0], others[1])),
      ]),
    ], [
      man,
      woman,
      ...others
    ]);
    await tester.pumpWidget(
      MaterialApp(home: CombinationHistoryScreen(history: history)),
    );
    await tester.tap(find.text('選手別'));
    await tester.pumpAndSettle();

    Future<void> select(String name) async {
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    double top(String text) => tester.getTopLeft(find.text(text)).dy;

    await select('A');
    expect(top('男性（1人）'), lessThan(top('女性（2人）')));
    await select('B');
    expect(top('女性（1人）'), lessThan(top('男性（2人）')));
  });
}
