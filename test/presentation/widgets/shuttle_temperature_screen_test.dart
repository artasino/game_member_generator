import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/l10n/app_localizations.dart';
import 'package:game_member_generator/presentation/screens/other_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  testWidgets('the shuttle guide opens below the manual and shows all ranges',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    PackageInfo.setMockInitialValues(
      appName: 'Game Member Generator',
      packageName: 'game_member_generator',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );

    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: OtherScreen(),
    ));
    await tester.pumpAndSettle();

    final support = tester.getTopLeft(find.text('サポート')).dy;
    final encouragement = tester.getTopLeft(find.text('応援')).dy;
    final appInfo = tester.getTopLeft(find.text('アプリ情報')).dy;
    expect(support, lessThan(encouragement));
    expect(encouragement, lessThan(appInfo));

    final entry = find.text('温度とシャトル早見表');
    expect(tester.getTopLeft(entry).dy,
        greaterThan(tester.getTopLeft(find.text('マニュアル')).dy));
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
