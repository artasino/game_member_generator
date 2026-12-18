import 'package:web/web.dart' as web;

const _key = 'gmgPracticePrep';

String? takePending() {
  try {
    final text = web.window.sessionStorage.getItem(_key);
    web.window.sessionStorage.removeItem(_key);
    return text;
  } catch (_) {
    return null;
  }
}

String get appUrl {
  final location = web.window.location;
  return '${location.origin}${location.pathname}';
}

bool get canOpen {
  try {
    final standalone =
        web.window.matchMedia('(display-mode: standalone)').matches;
    if (!standalone) return true;
    final navigator = web.window.navigator;
    final apple = RegExp(r'iPhone|iPad|iPod').hasMatch(navigator.userAgent) ||
        // iPad はパソコンの Safari と同じ名乗り方をするので、タッチで見分ける。
        navigator.platform == 'MacIntel' && navigator.maxTouchPoints > 1;
    return !apple;
  } catch (_) {
    return true;
  }
}
