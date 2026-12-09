import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/presentation/theme/app_colors.dart';
import 'package:game_member_generator/presentation/widgets/match_history_widgets.dart';

void main() {
  Future<void> pumpTag(
    WidgetTester tester, {
    required String name,
    Gender gender = Gender.male,
    bool isSelected = false,
    double maxWidth = 150,
  }) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: PlayerTag(
            player: Player(id: 'p', name: name, yomigana: '', gender: gender),
            isSelected: isSelected,
            onTap: () {},
            onLongPress: () {},
            scale: 1,
            maxWidth: maxWidth,
            preferredFontSize: 20,
          ),
        ),
      ),
    ));
  }

  BoxDecoration decorationOf(WidgetTester tester) {
    final container =
        tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    return container.decoration! as BoxDecoration;
  }

  /// 名前の Text が FittedBox で何倍に縮められて描かれているか。
  double nameScale(WidgetTester tester, String name) {
    final finder = find.text(name);
    final box = tester.renderObject<RenderBox>(finder);
    return tester.getRect(finder).width / box.size.width;
  }

  for (final (gender, color) in [
    (Gender.male, AppColors.male),
    (Gender.female, AppColors.female),
  ]) {
    testWidgets('$gender tag writes the name in the gender color',
        (tester) async {
      await pumpTag(tester, name: '田中', gender: gender);

      expect(tester.widget<Text>(find.text('田中')).style!.color, color);
      expect(find.byKey(const ValueKey('gender-bar')), findsNothing);
    });

    testWidgets('selected $gender tag keeps the gender color and is outlined',
        (tester) async {
      await pumpTag(tester, name: '田中', gender: gender, isSelected: true);

      // 塗らずに紺の枠で囲むので、選んでいても男女が分かる。
      expect(tester.widget<Text>(find.text('田中')).style!.color, color);
      final border = decorationOf(tester).border! as Border;
      expect(border.top.color, AppColors.primary);
    });
  }

  testWidgets('short name is drawn at full size', (tester) async {
    await pumpTag(tester, name: 'ABC');

    expect(nameScale(tester, 'ABC'), moreOrLessEquals(1));
  });

  testWidgets('long name shrinks no further than 85% and is ellipsized',
      (tester) async {
    const name = 'ABCDEFGHIJKLMNOPQRST';
    await pumpTag(tester, name: name);

    // 枠に収めるには 138 / 400 まで縮める必要があるが、85% で止まる。
    expect(nameScale(tester, name), moreOrLessEquals(0.85, epsilon: 0.01));
    final paragraph = tester.renderObject<RenderParagraph>(find.text(name));
    expect(paragraph.didExceedMaxLines, isTrue);
  });

  testWidgets('slightly long name shrinks to fit without ellipsis',
      (tester) async {
    // 枠からはみ出すが、85% まで縮めれば収まる長さ。
    const name = 'ABCDEFG';
    await pumpTag(tester, name: name);

    // 名前の幅は 150 - 余白 6 * 2 = 138。
    final textWidth =
        tester.renderObject<RenderBox>(find.text(name)).size.width;
    expect(textWidth, greaterThan(138));
    expect(nameScale(tester, name),
        moreOrLessEquals(138 / textWidth, epsilon: 0.001));
    final paragraph = tester.renderObject<RenderParagraph>(find.text(name));
    expect(paragraph.didExceedMaxLines, isFalse);
  });
}
