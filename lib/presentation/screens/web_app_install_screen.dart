import 'package:material_ui/material_ui.dart';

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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Card(
            child: Column(
              children: [
                for (final (index, step) in steps.indexed)
                  ListTile(
                    leading: CircleAvatar(child: Text('${index + 1}')),
                    title: Text(step),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
