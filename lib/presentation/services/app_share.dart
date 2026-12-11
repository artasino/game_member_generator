import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'app_share/stub.dart' if (dart.library.js_interop) 'app_share/web.dart'
    as platform;

/// アプリの紹介ページ。リンクを送ると、絵と説明つきで表示される。
const appShareUrl = 'https://game-member-generator.web.app/guide/';

const _shareText = '練習会のダブルスの組み合わせを自動で決めるアプリです。\n$appShareUrl';

/// どう共有したか。
enum AppShareOutcome { shared, copied }

/// 端末の共有画面でアプリを紹介する。共有画面が使えないときは、
/// URL をコピーする（メールアプリが開いてしまうのを避ける）。
Future<AppShareOutcome> shareApp() async {
  if (_canUseSystemShare()) {
    try {
      final result = await SharePlus.instance.share(
        ShareParams(text: _shareText, subject: 'Game Member Generator'),
      );
      if (result.status != ShareResultStatus.unavailable) {
        return AppShareOutcome.shared;
      }
    } catch (e) {
      debugPrint('Share failed: $e');
    }
  }
  await Clipboard.setData(const ClipboardData(text: appShareUrl));
  return AppShareOutcome.copied;
}

bool _canUseSystemShare() {
  if (kIsWeb) return platform.browserCanShare();
  return switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.macOS ||
    TargetPlatform.windows =>
      true,
    _ => false,
  };
}
