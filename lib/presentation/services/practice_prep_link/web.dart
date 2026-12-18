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
