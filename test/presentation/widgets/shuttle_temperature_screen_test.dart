import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/presentation/screens/other_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  testWidgets(
      'display settings expand on tap, support guides open and release notes appear',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    PackageInfo.setMockInitialValues(
      appName: 'Game Member Generator',
      packageName: 'game_member_generator',
      version: '2.3.0',
      buildNumber: '1',
      buildSignature: '',
    );

    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      if (const StringCodec().decodeMessage(message) ==
          'assets/changelog.json') {
        return const StringCodec().encodeMessage(
          '[{"version":"2.3.0","date":"2026/11/25","changes":["テスト用の変更概要"]}]',
        );
      }
      return null;
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ja'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: [Locale('ja')],
      home: OtherScreen(),
    ));
    await tester.pumpAndSettle();

    // 表示の設定は閉じていて、見出しを押すと開く。もう一度押すと閉じる。
    expect(find.text('テーマの色'), findsNothing);
    await tester.tap(find.text('表示'));
    await tester.pumpAndSettle();
    expect(find.text('テーマの色'), findsOneWidget);
    expect(find.text('文字の大きさ'), findsOneWidget);
    await tester.tap(find.text('表示'));
    await tester.pumpAndSettle();
    expect(find.text('テーマの色'), findsNothing);

    expect(find.text('サポート'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('データのバックアップ'), 200);
    // サポートはバックアップより上にある（スクロールで画面外に出ていてもよい）。
    final supportFinder = find.text('サポート');
    if (supportFinder.evaluate().isNotEmpty) {
      expect(tester.getTopLeft(supportFinder).dy,
          lessThan(tester.getTopLeft(find.text('データのバックアップ')).dy));
    }
    await tester.scrollUntilVisible(find.text('アプリ情報'), 200);
    expect(tester.getTopLeft(find.text('データのバックアップ')).dy,
        lessThan(tester.getTopLeft(find.text('応援')).dy));
    expect(tester.getTopLeft(find.text('応援')).dy,
        lessThan(tester.getTopLeft(find.text('アプリ情報')).dy));
    await tester.scrollUntilVisible(find.text('サポート'), -200);

    final appGuide = find.text('iPhoneにWebアプリを追加');
    await tester.ensureVisible(appGuide);
    await tester.tap(appGuide);
    await tester.pumpAndSettle();
    expect(find.textContaining('ウェブアプリとして開く'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final version = find.text('バージョン');
    await tester.ensureVisible(version);
    final releaseNote = find.textContaining('テスト用の変更概要');
    expect(releaseNote, findsNothing);
    await tester.tap(version);
    await tester.pumpAndSettle();
    expect(releaseNote, findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    final entry = find.text('温度とシャトル早見表');
    expect(tester.getTopLeft(entry).dy,
        greaterThan(tester.getTopLeft(find.text('マニュアル')).dy));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.text('ヨネックス水鳥シャトル'), findsOneWidget);
    for (final range in [
      '33°C以上',
      '27–33°C',
      '22–28°C',
      '17–23°C',
      '12–18°C',
      '7–13°C',
      '7°C以下',
    ]) {
      expect(find.text(range), findsOneWidget);
    }
    expect(find.textContaining('ヨネックス公式'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
