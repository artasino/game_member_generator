import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class WebAppInstallScreen extends StatelessWidget {
  const WebAppInstallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final steps = [
      '通信できる場所で、SafariまたはChromeでGame Member GeneratorのWeb版を開きます。',
      'Safariは「共有」を開きます。共有ボタンが見当たらない場合は「…」から「共有」を選びます。Chromeはアドレスバーの横の「共有」をタップします。',
      '共有メニューを下にスクロールして「ホーム画面に追加」を選びます。「ウェブアプリとして開く」が表示されたらオンにして、右上の「追加」をタップします。',
      'ホーム画面の「Game Member」アイコンから起動します。圏外で使う前に、通信できる状態で一度開き、機内モードでも同じアイコンから起動できることを確認します。',
    ];

    return Scaffold(
      appBar: AppBar(title: Text('iPhoneにWebアプリを追加')),
      backgroundColor: AppColors.card,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          for (final (index, step) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 32,
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        fontFamily: AppFonts.of(context).number,
                        fontSize: 24,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(step, style: const TextStyle(height: 1.7)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
