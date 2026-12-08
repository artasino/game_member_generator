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
    testWidgets('$gender tag uses the gender color for border and background',
        (tester) async {
      await pumpTag(tester, name: '田中', gender: gender);

      final decoration = decorationOf(tester);
      final border = decoration.border! as Border;
      expect(border.top.color, color);
      expect(border.top.width, 2);
      expect(decoration.color, color.withValues(alpha: 0.18));
    });
  }

  testWidgets('selected tag is filled so it stands out from male tags',
      (tester) async {
    await pumpTag(tester, name: '田中', isSelected: true);

    expect(decorationOf(tester).color, AppColors.primary);
    expect(tester.widget<Text>(find.text('田中')).style!.color, Colors.white);
  });

  testWidgets('short name is drawn at full size', (tester) async {
    await pumpTag(tester, name: 'ABC');

    expect(nameScale(tester, 'ABC'), moreOrLessEquals(1));
  });

  testWidgets('long name shrinks no further than 70% and is ellipsized',
      (tester) async {
    const name = 'ABCDEFGHIJKLMNOPQRST';
    await pumpTag(tester, name: name);

    // 枠に収めるには 130 / 400 まで縮める必要があるが、7割で止まる。
    expect(nameScale(tester, name), moreOrLessEquals(0.7, epsilon: 0.01));
    final paragraph = tester.renderObject<RenderParagraph>(find.text(name));
    expect(paragraph.didExceedMaxLines, isTrue);
  });

  testWidgets('slightly long name shrinks to fit without ellipsis',
      (tester) async {
    // 枠からはみ出すが、7割まで縮めれば収まる長さ。
    const name = 'ABCDEFGH';
    await pumpTag(tester, name: name);

    // 枠の中の幅は 150 - (余白 8 + 枠線 2) * 2 = 130。
    final textWidth =
        tester.renderObject<RenderBox>(find.text(name)).size.width;
    expect(textWidth, greaterThan(130));
    expect(nameScale(tester, name),
        moreOrLessEquals(130 / textWidth, epsilon: 0.001));
    final paragraph = tester.renderObject<RenderParagraph>(find.text(name));
    expect(paragraph.didExceedMaxLines, isFalse);
  });
}
