import 'dart:ui';

import 'browser_theme_color/stub.dart'
    if (dart.library.js_interop) 'browser_theme_color/web.dart' as impl;

/// ブラウザの上側（iPhone のホーム画面版のぼかし部分など）の色を変える。
/// Web 版のときだけ働き、ほかでは何もしない。
void setBrowserThemeColor(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  impl.setBrowserThemeColor('#${rgb.toRadixString(16).padLeft(6, '0')}');
}
