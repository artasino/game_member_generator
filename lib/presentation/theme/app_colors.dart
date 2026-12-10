import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';

abstract final class AppColors {
  static const background = Color(0xFFF5F6F8);
  static const card = Colors.white;
  static const outline = Color(0xFFDDE1E6);
  static const text = Color(0xFF18283E);

  /// テーマの色。設定で選べる。
  static Color get primary => appSettings.value.themeColor.color;

  /// 選んでいる状態の地の色。テーマの色をごく薄くしたもの。
  static Color get selected => Color.lerp(primary, Colors.white, 0.88)!;

  /// ダイアログ・シートの中の、少しだけ沈んだ面（検索欄の地など）。
  static const sunken = Color(0xFFF1F3F5);

  static const rest = Color(0xFFFFF2D6);

  /// 男女の色。設定で選べる。
  static Color get male => appSettings.value.genderColor.male;
  static Color get female => appSettings.value.genderColor.female;
  static const onRest = Color(0xFF614315);

  /// 削除・リセットなど取り消しにくい操作と、マイナスの金額。
  static const danger = Color(0xFFBA1A1A);

  /// プラスの金額や、できていることを示す印。
  static const positive = Color(0xFF2E7D32);

  /// 補足の文字（見出しの小さなラベル、算定額など）。
  static const muted = Color(0xFF6B778A);

  /// 混合ダブルスと、性別を問わないダブルスの印。
  static Color get mixedDoubles => appSettings.value.genderColor.mixedDoubles;
  static const fixedDoubles = Color(0xFF00796B);

  /// 1回目の組み合わせの回数の印。
  static const firstTime = Color(0xFF9E9E9E);

  /// 2回目以上の組み合わせの回数の印。
  static const repeat = Color(0xFFF57C00);
  static const repeatStrong = Color(0xFFE65100);

  /// 1回休みの印と、育児担当の印。
  static const oneRoundRest = Color(0xFF795548);
  static const childcare = Color(0xFFFF9800);
}
