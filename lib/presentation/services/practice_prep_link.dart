import 'practice_prep_link/stub.dart'
    if (dart.library.js_interop) 'practice_prep_link/web.dart' as platform;

/// 練習準備のリンク（アプリの URL の後ろに `#prep=` と準備の文を付けたもの）。
class PracticePrepLink {
  const PracticePrepLink._();

  /// リンクから開いたときの準備の文。1回読んだら消える。なければ null。
  static String? takePending() => platform.takePending();

  /// リンクを開くと、今使っているこのアプリに取り込めるか。iPhone・iPad の
  /// ホーム画面に追加したアプリでは、リンクはブラウザで開き、データも別なので
  /// 取り込めない。
  static bool get canOpen => platform.canOpen;

  /// このアプリの URL（# より前）。
  static String get appUrl => platform.appUrl;
}
