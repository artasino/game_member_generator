import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/session.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/domain/services/combination_history.dart';
import 'package:game_member_generator/presentation/screens/combination_history_screen.dart';
import 'package:material_ui/material_ui.dart';

Player player(String name) =>
    Player(id: name, name: name, yomigana: name, gender: Gender.male);

void main() {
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
      e
    ]);
    await tester.pumpWidget(
      MaterialApp(home: CombinationHistoryScreen(history: history)),
    );

    expect(find.text('A ・ B'), findsOneWidget);
    expect(find.text('A ・ D'), findsNothing);
    await tester.tap(find.text('同じコート'));
    await tester.pumpAndSettle();
    expect(find.text('A ・ D'), findsOneWidget);

    await tester.tap(find.text('選手別'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('選手を選ぶ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A').last);
    await tester.pumpAndSettle();
    expect(find.text('ペア 1回 ・ 同じコート 2回'), findsNWidgets(2));
    expect(find.text('ペア 0回 ・ 同じコート 2回'), findsOneWidget);
    expect(find.text('ペア 0回 ・ 同じコート 0回'), findsOneWidget);
  });
}
