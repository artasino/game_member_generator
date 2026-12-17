import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 画面の上の帯やボタンに使う色。男女（青・赤／オレンジ）や試合形式
/// （オレンジ・緑）の色とまぎれないものだけを選べるようにする。
enum ThemeColorOption {
  slate('スレート', Color(0xFF3B4A5E)),
  sumi('墨', Color(0xFF2B3138)),
  kogecha('こげ茶', Color(0xFF5A4636));

  final String label;
  final Color color;

  const ThemeColorOption(this.label, this.color);
}

/// 選手の名前の書体。
enum NameFontOption {
  udGothic('UDゴシック'),
  maruGothic('丸ゴシック'),
  notoSans('標準ゴシック'),
  roundedBold('太い丸ゴシック');

  final String label;

  const NameFontOption(this.label);
}

/// 男女の色。
enum GenderColorOption {
  blueRed('青と赤', Color(0xFF1565C0), Color(0xFFC2185B), Color(0xFFE65100)),

  /// 赤と緑が見分けにくい人にも区別しやすい組み合わせ。女子をオレンジに
  /// するので、混合ダブルスの印はオレンジから紫に変える。
  blueOrange('青とオレンジ', Color(0xFF0B63B5), Color(0xFFD55E00), Color(0xFF7B3FA0));

  final String label;
  final Color male;
  final Color female;
  final Color mixedDoubles;

  const GenderColorOption(
      this.label, this.male, this.female, this.mixedDoubles);
}

/// アプリ全体の文字の大きさ。
enum TextSizeOption {
  small('小さめ', 0.9),
  normal('標準', 1.0),
  large('大きめ', 1.15);

  final String label;
  final double factor;

  const TextSizeOption(this.label, this.factor);
}

/// 集金額を切り上げる単位（円）。
const List<int> roundingUnits = [1, 10, 50, 100, 500];

@immutable
class AppSettings {
  final ThemeColorOption themeColor;
  final NameFontOption nameFont;
  final GenderColorOption genderColor;
  final TextSizeOption textSize;
  final bool keepScreenOn;
  final bool showPairCount;
  final int roundingUnit;

  /// 参加表の画像から参加を設定する機能を使う。オンにすると、メンバーの
  /// 編集画面に「参加表での名前」が出る。
  final bool imageAttendance;

  /// 参加表の画像で、名前ではないと選んだ文字（比べやすくそろえたもの）。
  /// 次からは「誰か選んでください」に出さない。
  final List<String> ignoredAttendanceNames;

  const AppSettings({
    this.themeColor = ThemeColorOption.slate,
    this.nameFont = NameFontOption.udGothic,
    this.genderColor = GenderColorOption.blueRed,
    this.textSize = TextSizeOption.normal,
    this.keepScreenOn = true,
    this.showPairCount = true,
    this.roundingUnit = 100,
    this.imageAttendance = false,
    this.ignoredAttendanceNames = const [],
  });

  AppSettings copyWith({
    ThemeColorOption? themeColor,
    NameFontOption? nameFont,
    GenderColorOption? genderColor,
    TextSizeOption? textSize,
    bool? keepScreenOn,
    bool? showPairCount,
    int? roundingUnit,
    bool? imageAttendance,
    List<String>? ignoredAttendanceNames,
  }) =>
      AppSettings(
        themeColor: themeColor ?? this.themeColor,
        nameFont: nameFont ?? this.nameFont,
        genderColor: genderColor ?? this.genderColor,
        textSize: textSize ?? this.textSize,
        keepScreenOn: keepScreenOn ?? this.keepScreenOn,
        showPairCount: showPairCount ?? this.showPairCount,
        roundingUnit: roundingUnit ?? this.roundingUnit,
        imageAttendance: imageAttendance ?? this.imageAttendance,
        ignoredAttendanceNames:
            ignoredAttendanceNames ?? this.ignoredAttendanceNames,
      );

  Map<String, Object> toJson() => {
        'themeColor': themeColor.name,
        'nameFont': nameFont.name,
        'genderColor': genderColor.name,
        'textSize': textSize.name,
        'keepScreenOn': keepScreenOn,
        'showPairCount': showPairCount,
        'roundingUnit': roundingUnit,
        'imageAttendance': imageAttendance,
        'ignoredAttendanceNames': ignoredAttendanceNames,
      };

  /// 保存された値を読む。知らない値や壊れた値は既定値にする。
  factory AppSettings.fromJson(Map<String, dynamic> json) {
    const defaults = AppSettings();
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    final unit = json['roundingUnit'];
    return AppSettings(
      themeColor: pick(
          ThemeColorOption.values, json['themeColor'], defaults.themeColor),
      nameFont:
          pick(NameFontOption.values, json['nameFont'], defaults.nameFont),
      genderColor: pick(
          GenderColorOption.values, json['genderColor'], defaults.genderColor),
      textSize:
          pick(TextSizeOption.values, json['textSize'], defaults.textSize),
      keepScreenOn: json['keepScreenOn'] is bool
          ? json['keepScreenOn'] as bool
          : defaults.keepScreenOn,
      showPairCount: json['showPairCount'] is bool
          ? json['showPairCount'] as bool
          : defaults.showPairCount,
      roundingUnit:
          roundingUnits.contains(unit) ? unit as int : defaults.roundingUnit,
      imageAttendance: json['imageAttendance'] == true,
      ignoredAttendanceNames: [
        if (json['ignoredAttendanceNames'] case final List names)
          for (final name in names)
            if (name is String) name,
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeColor == themeColor &&
      other.nameFont == nameFont &&
      other.genderColor == genderColor &&
      other.textSize == textSize &&
      other.keepScreenOn == keepScreenOn &&
      other.showPairCount == showPairCount &&
      other.roundingUnit == roundingUnit &&
      other.imageAttendance == imageAttendance &&
      listEquals(other.ignoredAttendanceNames, ignoredAttendanceNames);

  @override
  int get hashCode => Object.hash(
      themeColor,
      nameFont,
      genderColor,
      textSize,
      keepScreenOn,
      showPairCount,
      roundingUnit,
      imageAttendance,
      Object.hashAll(ignoredAttendanceNames));
}

/// アプリの設定を持ち、変わったら知らせる。
class AppSettingsNotifier extends ValueNotifier<AppSettings> {
  AppSettingsNotifier() : super(const AppSettings());

  static const storageKey = 'gmg.settings.v1';

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null) return;
      value = AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('Failed to load settings: $e');
    }
  }

  Future<void> update(AppSettings settings) async {
    if (settings == value) return;
    value = settings;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(settings.toJson()));
    } catch (e) {
      debugPrint('Failed to save settings: $e');
    }
  }
}

/// アプリ全体で1つの設定。
final appSettings = AppSettingsNotifier();
