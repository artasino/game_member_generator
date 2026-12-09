import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
import '../../domain/entities/match_type.dart';
import '../../domain/entities/player.dart';
import '../../domain/entities/player_stats.dart';
import '../../domain/entities/player_with_stats.dart';
import '../theme/app_theme.dart';
import '../theme/app_colors.dart';
import 'common_widgets.dart';

export 'common_widgets.dart';

const _kPlayerChipAnimationDuration = Duration(milliseconds: 180);
const _kPlayerChipAnimationCurve = Curves.easeOutCubic;

/// メンバー画面で使う文字の最小の大きさ。
const double _kMinTextSize = 12;

/// 回数を出すメンバーの札の最小の幅。名前の長さで札の幅がばらつかないようにする。
const double _kStatsChipMinWidth = 136;

class SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const SectionHeader({
    super.key,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return AppSectionHeader(title: title, subtitle: subtitle);
  }
}

class GenderLabel extends StatelessWidget {
  final String label;
  final Color color;

  const GenderLabel({
    super.key,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class PlayerChip extends StatelessWidget {
  final PlayerWithStats playerWithStats;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onOpenMenu;
  final bool showCheckbox;
  final bool showStats;

  const PlayerChip({
    super.key,
    required this.playerWithStats,
    required this.onTap,
    required this.onLongPress,
    this.onOpenMenu,
    this.showCheckbox = false,
    this.showStats = false,
  });

  @override
  Widget build(BuildContext context) {
    final player = playerWithStats.player;
    final stats = playerWithStats.stats;
    final genderColor = GenderTheme.getColor(player.gender);
    final colorScheme = Theme.of(context).colorScheme;
    final token = _PlayerChipVisualToken.from(
      isActive: player.isActive,
      genderColor: genderColor,
      colorScheme: colorScheme,
    );

    final sameGenderCount = player.gender == Gender.male
        ? (stats.typeCounts[MatchType.maleDoubles] ?? 0)
        : (stats.typeCounts[MatchType.femaleDoubles] ?? 0);
    final mxCount = stats.typeCounts[MatchType.mixedDoubles] ?? 0;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: showCheckbox
            ? const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xs,
              )
            : EdgeInsets.zero,
        child: AnimatedOpacity(
          duration: _kPlayerChipAnimationDuration,
          curve: _kPlayerChipAnimationCurve,
          opacity: token.opacity,
          child: AnimatedContainer(
            duration: _kPlayerChipAnimationDuration,
            curve: _kPlayerChipAnimationCurve,
            constraints: BoxConstraints(
              minWidth: showStats ? _kStatsChipMinWidth : 0,
            ),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: token.backgroundColor,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(
                color: token.borderColor,
                width: token.borderWidth,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showCheckbox) ...[
                  _PlayerChipSelectionIcon(token: token),
                  const SizedBox(width: AppSpacing.xs),
                ],
                // 試合画面と同じく、名前の左の細い色の線で男女を見せる。
                Container(
                  key: const ValueKey('gender-bar'),
                  width: 4,
                  height: showStats ? 34 : 18,
                  decoration: BoxDecoration(
                    color: token.genderBarColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PlayerChipHeader(
                        player: player,
                        token: token,
                        onOpenMenu: onOpenMenu,
                      ),
                      if (player.isActive && player.lateArrivalRound != null)
                        Text(
                          '第${player.lateArrivalRound}試合から参加',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(fontSize: _kMinTextSize),
                        ),
                      if (showStats) ...[
                        const SizedBox(height: AppSpacing.xs),
                        _PlayerChipStats(
                          player: player,
                          stats: stats,
                          sameGenderCount: sameGenderCount,
                          mxCount: mxCount,
                          token: token,
                        ),
                      ]
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerChipHeader extends StatelessWidget {
  final Player player;
  final _PlayerChipVisualToken token;
  final VoidCallback? onOpenMenu;

  const _PlayerChipHeader({
    required this.player,
    required this.token,
    this.onOpenMenu,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Text(
              player.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFonts.of(context).name,
                fontSize: 16,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: token.nameColor,
              ),
            ),
          ),
        ),
        if (player.isMustRest) ...[
          const SizedBox(width: AppSpacing.xs),
          Tooltip(
            message: '一時休み',
            child: Icon(Icons.coffee_outlined,
                size: 14, color: token.mustRestIconColor),
          ),
        ],
        if (player.isEarlyDeparture) ...[
          const SizedBox(width: AppSpacing.xs),
          Tooltip(
            message: '早退',
            child: Icon(Icons.exit_to_app,
                size: 14, color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(width: AppSpacing.xs),
        InkResponse(
          onTap: onOpenMenu,
          radius: 18,
          child: Icon(
            Icons.more_horiz,
            size: 18,
            color: token.nameColor.withValues(alpha: 0.75),
          ),
        ),
      ],
    );
  }
}

class _PlayerChipStats extends StatelessWidget {
  final Player player;
  final PlayerStats stats;
  final int sameGenderCount;
  final int mxCount;
  final _PlayerChipVisualToken token;

  const _PlayerChipStats({
    required this.player,
    required this.stats,
    required this.sameGenderCount,
    required this.mxCount,
    required this.token,
  });

  @override
  Widget build(BuildContext context) {
    final strong = TextStyle(
      fontFamily: AppFonts.of(context).number,
      fontWeight: FontWeight.w700,
      color: token.statsStrongTextColor,
    );
    final typeParts = [
      if (sameGenderCount > 0)
        '${player.gender == Gender.male ? "男" : "女"}$sameGenderCount',
      if (mxCount > 0) '混$mxCount',
    ];
    // 出場・休みの回数を主に、種目別の回数は1回以上のときだけ添える。
    // 札の幅が広がらないよう、印は使わず1行の文字にする。
    return Text.rich(
      TextSpan(children: [
        // 数字の書体には漢字がないので、「出」「休」は日本語の書体のまま描く。
        const TextSpan(text: '出'),
        TextSpan(text: '${stats.totalMatches}', style: strong),
        const TextSpan(text: '・休'),
        TextSpan(text: '${stats.totalRests}', style: strong),
        if (typeParts.isNotEmpty) TextSpan(text: '  ${typeParts.join(' ')}'),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: _kMinTextSize,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: token.statsTextColor,
      ),
    );
  }
}

class _PlayerChipSelectionIcon extends StatelessWidget {
  final _PlayerChipVisualToken token;

  const _PlayerChipSelectionIcon({required this.token});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 24,
      height: 24,
      child: Center(
        child: Icon(
          token.selectionIcon,
          size: 18,
          color: token.selectionIconColor,
        ),
      ),
    );
  }
}

class _PlayerChipVisualToken {
  final double opacity;
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final IconData selectionIcon;
  final Color selectionIconColor;
  final Color nameColor;
  final Color mustRestIconColor;
  final Color statsStrongTextColor;
  final Color statsTextColor;
  final Color genderBarColor;

  const _PlayerChipVisualToken({
    required this.opacity,
    required this.backgroundColor,
    required this.borderColor,
    required this.borderWidth,
    required this.selectionIcon,
    required this.selectionIconColor,
    required this.nameColor,
    required this.mustRestIconColor,
    required this.statsStrongTextColor,
    required this.statsTextColor,
    required this.genderBarColor,
  });

  factory _PlayerChipVisualToken.from({
    required bool isActive,
    required Color genderColor,
    required ColorScheme colorScheme,
  }) {
    return _PlayerChipVisualToken(
      // 試合画面のペアの囲みと同じく、白い札を細い線で囲む。
      // 参加する人は、名前の後ろに男女の色をうっすら敷く。
      opacity: isActive ? 1.0 : 0.64,
      backgroundColor: isActive
          ? Color.alphaBlend(
              genderColor.withValues(alpha: 0.06), AppColors.card)
          : AppColors.card,
      borderColor: AppColors.outline,
      borderWidth: 1,
      selectionIcon: isActive ? Icons.check_circle : Icons.circle_outlined,
      selectionIconColor: isActive ? AppColors.primary : colorScheme.outline,
      genderBarColor:
          isActive ? genderColor : genderColor.withValues(alpha: 0.48),
      nameColor: isActive ? AppColors.text : colorScheme.onSurfaceVariant,
      mustRestIconColor: isActive ? AppColors.onRest : colorScheme.outline,
      statsStrongTextColor: isActive ? AppColors.text : colorScheme.outline,
      statsTextColor: isActive ? AppColors.muted : colorScheme.outline,
    );
  }
}
