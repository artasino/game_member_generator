import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const background = Color(0xFFF4F7FC);
  static const card = Colors.white;
  static const outline = Color(0xFFD8E1ED);
  static const text = Color(0xFF18283E);
  static const primary = Color(0xFF24569A);
  static const selected = Color(0xFFE6EFFB);
  static const rest = Color(0xFFFFF2D6);
  static const male = Color(0xFF1565C0);
  static const female = Color(0xFFC2185B);
  static const onRest = Color(0xFF614315);

  /// 削除・リセットなど取り消しにくい操作と、マイナスの金額。
  static const danger = Color(0xFFBA1A1A);

  /// プラスの金額や、できていることを示す印。
  static const positive = Color(0xFF2E7D32);

  /// 補足の文字（見出しの小さなラベル、算定額など）。
  static const muted = Color(0xFF6B778A);

  /// 混合ダブルスと、性別を問わないダブルスの印。
  static const mixedDoubles = Color(0xFFE65100);
  static const fixedDoubles = Color(0xFF00796B);

  /// 1回目の組み合わせの回数の印。
  static const firstTime = Color(0xFF9E9E9E);

  /// 2回目以上の組み合わせの回数の印。
  static const repeat = Color(0xFFF57C00);
  static const repeatStrong = Color(0xFFE65100);

  /// 1回休みの印と、育児担当の印。
  static const oneRoundRest = Color(0xFF795548);
  static const childcare = Color(0xFFFF9800);

  /// 試合画面のコート図。
  static const courtGreen = Color(0xFF2F8F5B);
  static const courtGreenDark = Color(0xFF237347);
  static const courtLine = Colors.white;
  static const courtNetMesh = Color(0xFFCFD8E3);
}
