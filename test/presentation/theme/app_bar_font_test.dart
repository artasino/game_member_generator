import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/presentation/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('app bar titles keep the Japanese font of the theme',
      (tester) async {
    late ThemeData theme;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        theme = AppTheme.light(context);
        return Theme(
          data: theme,
          child: Scaffold(
            appBar: AppBar(
              title: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('第2試合', style: AppTheme.appBarTitleStyle),
                  Text('2 試合中 2 試合目', style: AppTheme.appBarSubtitleStyle),
                ],
              ),
            ),
            body: const Text('本文'),
          ),
        );
      }),
    ));
    // 書体の読み込みに失敗しても、指定された書体の名前は確認できる。
    tester.takeException();

    String? familyOf(String text) => tester
        .renderObject<RenderParagraph>(find.text(text))
        .text
        .style
        ?.fontFamily;

    final themeFamily = theme.textTheme.titleLarge?.fontFamily;
    expect(themeFamily, isNotNull);
    // 書体を持たない見出しの決まりを帯で使っても、テーマの日本語の書体になる。
    expect(familyOf('第2試合'), themeFamily);
    expect(familyOf('2 試合中 2 試合目'), themeFamily);
    expect(theme.appBarTheme.titleTextStyle?.fontSize,
        AppTheme.appBarTitleStyle.fontSize);
    expect(theme.appBarTheme.titleTextStyle?.fontWeight,
        AppTheme.appBarTitleStyle.fontWeight);
  });
}
