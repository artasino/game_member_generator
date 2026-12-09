import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
import '../theme/app_theme.dart';
import '../theme/app_colors.dart';

/// アプリ全体で統一されたセクションヘッダー
class AppSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// 見出しの右に並べる小さな部品（ボタンなど）。行の高さは変えない。
  final Widget? titleTrailing;

  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.titleTrailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            if (titleTrailing != null) ...[
              const SizedBox(width: 4),
              titleTrailing!,
            ],
          ],
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// アプリ全体で統一されたバッジ（ラベル）
class AppBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool isFilled;
  final double scale;

  const AppBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.isFilled = false,
    this.scale = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 2 * scale),
      decoration: BoxDecoration(
        color: isFilled ? color : color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.sm * scale),
        border: isFilled
            ? null
            : Border.all(color: color.withValues(alpha: 0.4), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon,
                size: 12 * scale,
                color:
                    isFilled ? Theme.of(context).colorScheme.onPrimary : color),
            SizedBox(width: 4 * scale),
          ],
          Text(
            label,
            textScaler: textScaler,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: (theme.textTheme.labelSmall?.fontSize ?? 11) * scale,
              fontWeight: FontWeight.w900,
              color: isFilled ? theme.colorScheme.onPrimary : color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 性別に応じた色やスタイルを提供するユーティリティ
class GenderTheme {
  static Color getColor(Gender gender) =>
      gender == Gender.male ? AppColors.male : AppColors.female;

  static IconData getIcon(Gender gender) =>
      gender == Gender.male ? Icons.male : Icons.female;
}

/// ダイアログなどで使用する統一されたアクションボタン
/// main.dart の theme で設定されたスタイルを継承します
class AppActionButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final Color? color;

  const AppActionButton({
    super.key,
    required this.label,
    this.onPressed,
    this.isPrimary = true,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    if (isPrimary) {
      return FilledButton(
        onPressed: onPressed,
        style: color != null
            ? FilledButton.styleFrom(backgroundColor: color)
            : null,
        child: Text(label),
      );
    }
    return TextButton(
      onPressed: onPressed,
      style:
          color != null ? TextButton.styleFrom(foregroundColor: color) : null,
      child: Text(label),
    );
  }
}
