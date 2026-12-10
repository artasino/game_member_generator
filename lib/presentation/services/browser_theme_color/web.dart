import 'dart:js_interop';

@JS('gmgSetThemeColor')
external void _gmgSetThemeColor(JSString hex);

@JS('gmgSetThemeColor')
external JSAny? get _gmgSetThemeColorFunction;

void setBrowserThemeColor(String hex) {
  // index.html が用意する関数。古いページで無ければ何もしない。
  if (_gmgSetThemeColorFunction == null) return;
  _gmgSetThemeColor(hex.toJS);
}
