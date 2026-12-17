import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/services/attendance_image_matcher.dart';
import 'package:game_member_generator/presentation/widgets/image_attendance_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const player =
      Player(id: 'a', name: '大森', yomigana: 'おおもり', gender: Gender.male);

  Future<ImageAttendanceDecision? Function()> open(
      WidgetTester tester, List<String> unmatched) async {
    ImageAttendanceDecision? decision;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => decision = await showImageAttendanceDialog(
            context,
            AttendanceMatchResult(
                const [AttendanceMatch(player, '大森')], unmatched, null),
            [player],
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => decision;
  }

  testWidgets('「登録しない」を選んだ文字は、誰にも結びつけず次から出さない', (tester) async {
    final decision = await open(tester, ['SHARE']);

    await tester.tap(find.text('SHARE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('登録しない'));
    await tester.pumpAndSettle();
    expect(find.text('登録しない'), findsOneWidget);

    await tester.tap(find.text('参加にする'));
    await tester.pumpAndSettle();
    expect(decision()!.notNames, {'SHARE'});
    expect(decision()!.newAliases, isEmpty);
    expect(decision()!.newPlayers, isEmpty);
    expect(decision()!.attendingIds, {'a'});
  });

  testWidgets('「メンバーにいないので登録」で、新しいメンバーとして参加にする', (tester) async {
    final decision = await open(tester, ['みさき']);

    await tester.tap(find.text('みさき'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('メンバーにいないので登録'));
    await tester.pumpAndSettle();

    // ひらがなの名前は、よみがなも入っている。性別は選ぶまで登録できない。
    expect(find.widgetWithText(TextField, 'みさき'), findsNWidgets(2));
    await tester.tap(find.text('登録'));
    await tester.pumpAndSettle();
    expect(find.text('名前・よみがな・性別を入れてください'), findsOneWidget);

    await tester.tap(find.text('女性'));
    await tester.tap(find.text('登録'));
    await tester.pumpAndSettle();
    expect(find.text('新しく登録'), findsOneWidget);
    expect(find.text('参加表 2人のうち 2人を参加にします'), findsNothing);
    expect(find.text('2人を参加にします'), findsOneWidget);

    await tester.tap(find.text('参加にする'));
    await tester.pumpAndSettle();
    final added = decision()!.newPlayers.single;
    expect(added.name, 'みさき');
    expect(added.yomigana, 'みさき');
    expect(added.gender, Gender.female);
    expect(decision()!.attendingIds, {'a', added.id});
    expect(decision()!.newAliases, {added.id: 'みさき'});
  });
}
