import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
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

/// 性別に応じた色やスタイルを提供するユーティリティ
class GenderTheme {
  static Color getColor(Gender gender) =>
      gender == Gender.male ? AppColors.male : AppColors.female;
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
