import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../settings/app_settings.dart';
import 'app_colors.dart';

class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double fabBottomOffset = 80;
}

/// 角の丸み。画面ごとにばらばらの値を使わず、ここから選ぶ。
class AppRadius {
  static const double xs = 2;

  /// 男・女などの小さな札。
  static const double tag = 4;
  static const double sm = 8;
  static const double md = 10;

  /// カード・ボタン・入力欄。
  static const double lg = 12;

  /// 大きめの入力欄と、カードの中の囲み。
  static const double xl = 16;

  /// 画面下から出るシートの上の角と、目立たせたい囲み。
  static const double sheetTop = 20;
}

/// 試合画面の書体。名前は遠くから読みやすい UD 書体、数字は欧文の書体にする。
/// テーマに入っていないとき（テストなど）は、標準の書体で描く。
@immutable
class AppFonts extends ThemeExtension<AppFonts> {
  /// 選手名の書体。
  final String? name;

  /// コート番号・VS・試合形式の書体。
  final String? number;

  const AppFonts({this.name, this.number});

  static AppFonts of(BuildContext context) =>
      Theme.of(context).extension<AppFonts>() ?? const AppFonts();

  @override
  AppFonts copyWith({String? name, String? number}) =>
      AppFonts(name: name ?? this.name, number: number ?? this.number);

  @override
  AppFonts lerp(AppFonts? other, double t) => t < 0.5 ? this : other ?? this;
}

class AppTheme {
  /// 画面上部の帯の見出し。全画面で同じ大きさ・太さにそろえる。
  ///
  /// 書体は持たないので、帯ではテーマの書体（日本語の書体）を重ねて使う。
  /// [AppBarTheme.titleTextStyle] には [light] の中でテーマの書体と合わせて渡す。
  static const appBarTitleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: Colors.white,
  );

  /// 見出しの下に添える補足（日付・何試合目か）。
  static const appBarSubtitleStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: Colors.white70,
  );

  /// 選手名の書体の名前。オフライン用の Web 版では同梱した書体を使う
  /// （prepare_web_offline.py）。
  static String? nameFontFamily(NameFontOption option) {
    const offlineFont = kIsWeb && bool.fromEnvironment('OFFLINE_WEB_FONT');
    return switch (option) {
      NameFontOption.udGothic => offlineFont
          ? 'OfflineBIZUDPGothic'
          : GoogleFonts.bizUDPGothic(fontWeight: FontWeight.w700).fontFamily,
      NameFontOption.maruGothic => offlineFont
          ? 'OfflineZenMaruGothic'
          : GoogleFonts.zenMaruGothic(fontWeight: FontWeight.w700).fontFamily,
      NameFontOption.notoSans => offlineFont
          ? 'OfflineNotoSansJP'
          : GoogleFonts.notoSansJp(fontWeight: FontWeight.w700).fontFamily,
      NameFontOption.roundedBold => offlineFont
          ? 'OfflineMPLUSRounded1c'
          : GoogleFonts.mPlusRounded1c(fontWeight: FontWeight.w700).fontFamily,
    };
  }

  static ThemeData light(BuildContext context) {
    final colorScheme =
        ColorScheme.fromSeed(seedColor: AppColors.primary).copyWith(
      primary: AppColors.primary,
      secondary: Colors.pink.shade600,
      // 面の色は青みを入れず、白と薄いグレーだけにする。
      // 選んだ状態はテーマ色を薄くした色で示す。
      surface: AppColors.card,
      onSurface: AppColors.text,
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: AppColors.card,
      surfaceContainerLow: AppColors.card,
      surfaceContainer: AppColors.background,
      surfaceContainerHigh: AppColors.sunken,
      surfaceContainerHighest: AppColors.sunken,
      primaryContainer: AppColors.selected,
      onPrimaryContainer: AppColors.text,
      secondaryContainer: AppColors.selected,
      onSecondaryContainer: AppColors.text,
      outlineVariant: AppColors.outline,
    );
    const offlineFont = kIsWeb && bool.fromEnvironment('OFFLINE_WEB_FONT');
    final baseTextTheme = Theme.of(context).textTheme;
    final textTheme = offlineFont
        ? baseTextTheme.apply(fontFamily: 'OfflineNotoSansJP').copyWith(
              displayMedium: baseTextTheme.displayMedium?.copyWith(
                fontFamily: 'OfflineNotoSansJP',
                fontWeight: FontWeight.w900,
                letterSpacing: 2.0,
                color: const Color(0xFF2C3E50),
              ),
              labelLarge: baseTextTheme.labelLarge?.copyWith(
                fontFamily: 'OfflineNotoSansJP',
                fontWeight: FontWeight.bold,
              ),
            )
        : GoogleFonts.notoSansJpTextTheme(baseTextTheme).copyWith(
            displayMedium: GoogleFonts.notoSansJp(
              fontWeight: FontWeight.w900,
              letterSpacing: 2.0,
              color: const Color(0xFF2C3E50),
            ),
            labelLarge: GoogleFonts.kanit(fontWeight: FontWeight.bold),
          );

    // オフライン用の Web 版は、書体を同梱する（prepare_web_offline.py）。
    // 選手名の書体は設定で選ぶ。
    final fonts = AppFonts(
      name: nameFontFamily(appSettings.value.nameFont),
      number: offlineFont
          ? 'OfflineOutfit'
          : GoogleFonts.outfit(fontWeight: FontWeight.w700).fontFamily,
    );

    return ThemeData(
      extensions: [fonts],
      colorScheme: colorScheme,
      fontFamily: offlineFont ? 'OfflineNotoSansJP' : null,
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        // 帯の見出しは、テーマの書体を引き継がない。書体を含めて渡さないと、
        // オフライン用の Web 版では日本語の文字が □ になる。
        titleTextStyle:
            (textTheme.titleLarge ?? const TextStyle()).merge(appBarTitleStyle),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.primary,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final style = textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ) ??
              const TextStyle(fontWeight: FontWeight.w500);
          if (states.contains(WidgetState.selected)) {
            return style.copyWith(
              color: colorScheme.primary,
              fontWeight: FontWeight.w700,
            );
          }
          return style.copyWith(color: colorScheme.onSurfaceVariant);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: colorScheme.onPrimary, size: 22);
          }
          return IconThemeData(color: colorScheme.onSurfaceVariant, size: 22);
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        selectedColor: colorScheme.secondaryContainer,
        side: BorderSide(color: colorScheme.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.card,
        modalBackgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: AppColors.outline,
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: AppColors.card,
        surfaceTintColor: Colors.transparent,
      ),
      // 入力欄は、白い地に細い線の箱でそろえる。
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primaryContainer,
        foregroundColor: colorScheme.onPrimaryContainer,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.md,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
      ),
      textTheme: textTheme,
    );
  }
}
