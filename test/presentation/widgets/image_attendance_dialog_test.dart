import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/services/attendance_image_matcher.dart';
import 'package:game_member_generator/presentation/widgets/image_attendance_dialog.dart';

void main() {
  testWidgets('読み間違いの文字は「名前ではない」にでき、誰にも結びつけない', (tester) async {
    const player =
        Player(id: 'a', name: '大森', yomigana: '', gender: Gender.male);
    ImageAttendanceDecision? decision;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => decision = await showImageAttendanceDialog(
            context,
            const AttendanceMatchResult(
                [AttendanceMatch(player, '大森')], ['SHARE'], null),
            [player],
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('SHARE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('名前ではない（読み間違い）'));
    await tester.pumpAndSettle();
    expect(find.text('名前ではない'), findsOneWidget);

    await tester.tap(find.text('参加にする'));
    await tester.pumpAndSettle();
    expect(decision!.notNames, {'SHARE'});
    expect(decision!.newAliases, isEmpty);
    expect(decision!.attendingIds, {'a'});
  });
}
