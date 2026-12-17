import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// 「その他」に置く、見た目と試合画面の設定。
class DisplaySettingsTiles extends StatelessWidget {
  const DisplaySettingsTiles({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: appSettings,
      builder: (context, settings, _) {
        void save(AppSettings next) => appSettings.update(next);
        return Column(
          children: [
            _ChoiceTile<ThemeColorOption>(
              title: 'テーマの色',
              current: settings.themeColor,
              options: ThemeColorOption.values,
              label: (o) => o.label,
              // 色を選ぶので、その色の見本を添える。
              preview: (o) => Container(
                width: 28,
                height: 20,
                decoration: BoxDecoration(
                  color: o.color,
                  borderRadius: BorderRadius.circular(AppRadius.tag),
                ),
              ),
              onChanged: (o) => save(settings.copyWith(themeColor: o)),
            ),
            const Divider(height: 0),
            _ChoiceTile<NameFontOption>(
              title: '名前の書体',
              current: settings.nameFont,
              options: NameFontOption.values,
              label: (o) => o.label,
              preview: (o) => _FontSample(option: o),
              onChanged: (o) => save(settings.copyWith(nameFont: o)),
            ),
            const Divider(height: 0),
            _ChoiceTile<GenderColorOption>(
              title: '男女の色',
              current: settings.genderColor,
              options: GenderColorOption.values,
              label: (o) => o.label,
              description: (o) => o == GenderColorOption.blueOrange
                  ? '赤と緑が見分けにくい人にも区別しやすい色'
                  : null,
              preview: (o) => _GenderSample(option: o),
              onChanged: (o) => save(settings.copyWith(genderColor: o)),
            ),
            const Divider(height: 0),
            _ChoiceTile<TextSizeOption>(
              title: '文字の大きさ',
              current: settings.textSize,
              options: TextSizeOption.values,
              label: (o) => o.label,
              onChanged: (o) => save(settings.copyWith(textSize: o)),
            ),
            const Divider(height: 0),
            SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              title: const Text('試合中は画面を消さない'),
              subtitle: const Text('試合のタブを開いている間'),
              value: settings.keepScreenOn,
              onChanged: (v) => save(settings.copyWith(keepScreenOn: v)),
            ),
            const Divider(height: 0),
            SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              title: const Text('ペアの回数を表示'),
              subtitle: const Text('試合画面の「2回目」などの表示'),
              value: settings.showPairCount,
              onChanged: (v) => save(settings.copyWith(showPairCount: v)),
            ),
            const Divider(height: 0),
            SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              title: const Text('画像から参加を設定'),
              subtitle: const Text('参加表のスクリーンショットから参加メンバーを選ぶ。'
                  'メンバーの編集に「参加表での名前」が出ます'),
              value: settings.imageAttendance,
              onChanged: (v) => save(settings.copyWith(imageAttendance: v)),
            ),
            if (settings.imageAttendance &&
                settings.ignoredAttendanceNames.isNotEmpty)
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                title: const Text('「登録しない」を元に戻す'),
                subtitle: Text('「登録しない」を選んで出さないことにした文字'
                    '（${settings.ignoredAttendanceNames.length}件）を、また出すようにします'),
                trailing: TextButton(
                  onPressed: () =>
                      save(settings.copyWith(ignoredAttendanceNames: const [])),
                  child: const Text('元に戻す'),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 「その他」に置く、費用計算の設定。
class ExpenseSettingsTiles extends StatelessWidget {
  const ExpenseSettingsTiles({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: appSettings,
      builder: (context, settings, _) => _ChoiceTile<int>(
        title: '集金額の切り上げ',
        current: settings.roundingUnit,
        options: roundingUnits,
        label: (unit) => unit == 1 ? '切り上げない' : '$unit円単位',
        onChanged: (unit) =>
            appSettings.update(settings.copyWith(roundingUnit: unit)),
      ),
    );
  }
}

/// 今の値を右に出し、押すと選択肢を開く行。
class _ChoiceTile<T> extends StatelessWidget {
  final String title;
  final T current;
  final List<T> options;
  final String Function(T) label;
  final String? Function(T)? description;
  final Widget Function(T)? preview;
  final ValueChanged<T> onChanged;

  const _ChoiceTile({
    super.key,
    required this.title,
    required this.current,
    required this.options,
    required this.label,
    required this.onChanged,
    this.description,
    this.preview,
  });

  Future<void> _choose(BuildContext context) async {
    final chosen = await showDialog<T>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in options)
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                title: Text(label(option)),
                subtitle: description?.call(option) == null
                    ? null
                    : Text(description!(option)!),
                leading: preview?.call(option),
                trailing: option == current
                    ? Icon(Icons.check, color: AppColors.primary)
                    : null,
                onTap: () => Navigator.pop(context, option),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
        ],
      ),
    );
    if (chosen != null && chosen != current) onChanged(chosen);
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      title: Text(title),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label(current),
            style: const TextStyle(color: AppColors.muted, fontSize: 14),
          ),
          const Icon(Icons.chevron_right, color: AppColors.muted),
        ],
      ),
      onTap: () => _choose(context),
    );
  }
}

/// 書体の見本。その書体で名前を書く。
class _FontSample extends StatelessWidget {
  final NameFontOption option;

  const _FontSample({required this.option});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      child: Text(
        '佐藤',
        style: TextStyle(
          fontFamily: AppTheme.nameFontFamily(option),
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.text,
        ),
      ),
    );
  }
}

/// 男女の色の見本。
class _GenderSample extends StatelessWidget {
  final GenderColorOption option;

  const _GenderSample({required this.option});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: '男', style: TextStyle(color: option.male)),
          const TextSpan(text: ' '),
          TextSpan(text: '女', style: TextStyle(color: option.female)),
        ]),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
    );
  }
}
