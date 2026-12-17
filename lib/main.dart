import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:game_member_generator/config/app_config.dart';
import 'package:game_member_generator/infrastructure/persistence/app_repositories.dart';
import 'infrastructure/persistence/repository_provider_web.dart';
import 'presentation/di/app_scope.dart';
import 'presentation/screens/main_navigation_screen.dart';
import 'presentation/services/browser_theme_color.dart';
import 'presentation/settings/app_settings.dart';
import 'presentation/theme/app_colors.dart';
import 'presentation/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 設定ファイルの読み込み
  await AppConfig.load();

  // プラットフォームごとの永続化リポジトリを準備
  final repositories = await createRepositories();

  // 色・書体・文字の大きさなどの設定
  await appSettings.load();

  runApp(MyApp(
    repositories: repositories,
  ));
}

class MyApp extends StatefulWidget {
  final AppRepositories repositories;

  const MyApp({
    super.key,
    required this.repositories,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    appSettings.addListener(_onSettingsChanged);
    setBrowserThemeColor(AppColors.primary);
  }

  @override
  void dispose() {
    appSettings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  /// 色や書体は、テーマを使わずに直接読んでいる画面もある。
  /// 開いている画面の状態は保ったまま、すべてを描き直す。
  void _onSettingsChanged() {
    setBrowserThemeColor(AppColors.primary);
    setState(() {});
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    final textFactor = appSettings.value.textSize.factor;
    return AppScope(
      repositories: widget.repositories,
      child: MaterialApp(
        title: 'Game Member Generator',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(context),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ja')],
        locale: const Locale('ja'),
        // 文字の大きさの設定を、端末の文字の大きさに掛け合わせる。
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler:
                  TextScaler.linear(media.textScaler.scale(1) * textFactor),
            ),
            child: child!,
          );
        },
        home: const MainNavigationScreen(),
      ),
    );
  }
}
