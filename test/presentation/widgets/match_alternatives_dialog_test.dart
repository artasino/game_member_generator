import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/game.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/entities/team.dart';
import 'package:game_member_generator/presentation/widgets/match_alternatives_dialog.dart';

void main() {
  for (final acceptAlternative in [false, true]) {
    testWidgets(
        'shows both court assignments and returns choice $acceptAlternative',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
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
                    normal: List.generate(
                      3,
                      (i) => _game('通常${i + 1}', MatchType.maleDoubles),
                    ),
                    alternative: List.generate(
                      3,
                      (i) => _game('別案${i + 1}', MatchType.mixedDoubles),
                    ),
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
      expect(find.textContaining('田中さん（2回連続休み）'), findsOneWidget);
      expect(find.text('コート 1 · MD'), findsOneWidget);
      expect(find.text('通常1A・通常1B'), findsOneWidget);

      await tester.tap(find.text('顔ぶれを変える案'));
      await tester.pumpAndSettle();
      expect(find.text('コート 1 · XD'), findsOneWidget);
      expect(find.text('別案1A・別案1B'), findsOneWidget);
      expect(find.textContaining('田中さん（2回連続休み）'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -220));
      await tester.pumpAndSettle();
      expect(find.text('コート 3 · XD').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(acceptAlternative ? '顔ぶれを変える' : '連続休みを抑える'));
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
