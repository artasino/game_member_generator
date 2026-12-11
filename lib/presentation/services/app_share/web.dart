import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// ブラウザに共有の機能（Web Share API）があるか。
bool browserCanShare() {
  final navigator = globalContext.getProperty<JSObject?>('navigator'.toJS);
  return navigator?.has('share') ?? false;
}
