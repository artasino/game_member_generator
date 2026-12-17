import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/presentation/settings/app_settings.dart';
import 'package:game_member_generator/presentation/theme/app_colors.dart';
import 'package:game_member_generator/presentation/widgets/common_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => appSettings.value = const AppSettings());

  test('settings survive a save and load', () async {
    SharedPreferences.setMockInitialValues({});
    const changed = AppSettings(
      themeColor: ThemeColorOption.kogecha,
      nameFont: NameFontOption.maruGothic,
      genderColor: GenderColorOption.blueOrange,
      textSize: TextSizeOption.large,
      keepScreenOn: false,
      showPairCount: false,
      roundingUnit: 50,
      imageAttendance: true,
      ignoredAttendanceNames: ['ゐ゙ar', '党'],
    );
    await appSettings.update(changed);

    final loaded = AppSettingsNotifier();
    await loaded.load();
    expect(loaded.value, changed);
  });

  test('unknown or broken values fall back to the defaults', () async {
    SharedPreferences.setMockInitialValues({
      AppSettingsNotifier.storageKey: jsonEncode({
        'themeColor': 'neon',
        'textSize': 'large',
        'keepScreenOn': 'yes',
        'roundingUnit': 30,
      }),
    });
    final loaded = AppSettingsNotifier();
    await loaded.load();

    expect(loaded.value.themeColor, ThemeColorOption.slate);
    expect(loaded.value.textSize, TextSizeOption.large);
    expect(loaded.value.keepScreenOn, isTrue);
    expect(loaded.value.roundingUnit, 100);
  });

  test('gender and theme colors follow the settings', () {
    expect(GenderTheme.getColor(Gender.female), const Color(0xFFC2185B));

    appSettings.value = const AppSettings(
      themeColor: ThemeColorOption.sumi,
      genderColor: GenderColorOption.blueOrange,
    );

    expect(AppColors.primary, ThemeColorOption.sumi.color);
    expect(GenderTheme.getColor(Gender.female),
        GenderColorOption.blueOrange.female);
    // 女子をオレンジにするときは、混合ダブルスの印をオレンジ以外にする。
    expect(AppColors.mixedDoubles, isNot(AppColors.female));
  });
}
