import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../domain/entities/court_settings.dart';
import '../../domain/entities/game.dart';
import '../../domain/entities/gender.dart';
import '../../domain/entities/match_type.dart';
import '../../domain/entities/player.dart';
import '../../domain/entities/player_stats_pool.dart';
import '../../domain/entities/session.dart';
import '../../domain/entities/team.dart';
import '../../domain/services/auto_match_type_service.dart';
import '../notifiers/session_notifier.dart';
import '../theme/app_colors.dart';
import 'common_widgets.dart';

class MatchHistoryLayoutTokens {
  const MatchHistoryLayoutTokens._();

  static const int maxColumns = 3;
  static const double minCardWidthBase = 280;
  static const double minCardWidthLarge = 380;
  static const double maxCardWidthBase = 520;
  static const double maxCardWidthLarge = 620;
  static const double maxSingleColumnCardWidth = 680;
  static const double maxPortraitCardWidth = 840;
  static const double standardNameFontSize = 20;
  static const double maxSingleColumnNameFontSize = 26;
  static const double maxWideSingleColumnNameFontSize = 34;
  static const double nameGrowthStartWidth = 480;
  static const double nameGrowthEndWidth = 700;
  // Includes the header, two name rows, card padding and vertical margins.
  static const double singleColumnCardHeightBudget = 144;
  static const double twoColumnBreakpoint = 760;
  static const double threeColumnBreakpoint = 1120;
  static const double compactPlayerTagWidth = 180;
  static const double tightPlayerTagWidth = 145;
  static const int longNameWarningLength = 8;
  static const double extremeNarrowWidth = 560;
  static const double extremeWideWidth = 1600;

  // Vertical spacing tokens for compactness
  static const double playerTagHeightBase = 38.0;
  static const double vsDividerHeightBase = 44.0;
  static const double cardHeaderVerticalPadding = 4.0;
  static const double cardBodyPadding = 8.0;
  static const double gameCardSpacing = 12.0;
  static const double compactGameCardSpacing = 8.0;
}

/// 試合形式に応じたテーマカラーを取得
Color _getMatchTypeColor(MatchType type) {
  return switch (type) {
    MatchType.maleDoubles => AppColors.male,
    MatchType.femaleDoubles => AppColors.female,
    MatchType.mixedDoubles => Colors.orange.shade900,
    MatchType.fixedDoubles => Colors.teal.shade700,
  };
}

class GamesArea extends StatelessWidget {
  final Session session;
  final List<Session>? allSessions;
  final PlayerStatsPool pool;
  final double scale;
  final double screenWidth;
  final double availableHeight;
  final Player? selectedPlayer;
  final Function(Player) onPlayerTap;
  final Function(Player) onPlayerLongPress;
  final bool showPairInfo;

  const GamesArea({
    super.key,
    required this.session,
    this.allSessions,
    required this.pool,
    required this.scale,
    required this.screenWidth,
    this.availableHeight = 0,
    this.selectedPlayer,
    required this.onPlayerTap,
    required this.onPlayerLongPress,
    this.showPairInfo = true,
  });

  @override
  Widget build(BuildContext context) {
    final int count = session.games.length;
    final portraitStack =
        MediaQuery.orientationOf(context) == Orientation.portrait &&
            count <= 3;
    final spacing = MatchHistoryLayoutTokens.gameCardSpacing * scale;
    final textEnlarged = MediaQuery.textScalerOf(context)
            .scale(MatchHistoryLayoutTokens.standardNameFontSize) >
        MatchHistoryLayoutTokens.standardNameFontSize;
    final fourCourtsFitAcross = count == 4 &&
        !textEnlarged &&
        _calculateCardWidth(2, spacing) >= _minCardWidth;
    final cross = portraitStack
        ? 1
        : fourCourtsFitAcross
            ? 2
            : _calculateCrossAxisCount(count, spacing);
    final singleColumn = cross == 1;
    final rows = (count / cross).ceil();
    final baseCardsHeight =
        rows * MatchHistoryLayoutTokens.singleColumnCardHeightBudget * scale;
    final runSpacing = (singleColumn || count == 4) &&
            rows > 1 &&
            availableHeight > 0 &&
            availableHeight < baseCardsHeight + (rows - 1) * spacing
        ? MatchHistoryLayoutTokens.compactGameCardSpacing * scale
        : spacing;
    final cardScale = count == 4 && !textEnlarged && availableHeight > 0
        ? scale *
            ((availableHeight - (rows - 1) * runSpacing) / baseCardsHeight)
                .clamp(0.85, 1.0)
        : scale;
    final nameFontSize = singleColumn && count > 0
        ? _singleColumnNameFontSize(rows, runSpacing, cardScale, textEnlarged)
        : null;
    final maxCardWidth = portraitStack
        ? MatchHistoryLayoutTokens.maxPortraitCardWidth
        : singleColumn
            ? MatchHistoryLayoutTokens.maxSingleColumnCardWidth
            : _maxCardWidth;
    final double cardWidth = _calculateCardWidth(cross, spacing).clamp(
      0,
      maxCardWidth,
    );
    _logLayoutMetrics(gameCount: count, columns: cross, cardWidth: cardWidth);

    return Wrap(
      spacing: spacing,
      runSpacing: runSpacing,
      alignment: WrapAlignment.center,
      children: session.games.asMap().entries.map((e) {
        final game = e.value;
        final fourPlayerCount = _calculateFourPlayerMatchCount(game);
        return SizedBox(
          width: cardWidth.clamp(0, screenWidth),
          child: GameCard(
            index: e.key,
            game: game,
            fourPlayerCount: fourPlayerCount,
            pool: pool,
            scale: cardScale,
            session: session,
            selectedPlayer: selectedPlayer,
            onPlayerTap: onPlayerTap,
            onPlayerLongPress: onPlayerLongPress,
            showPairInfo: showPairInfo,
            singleColumn: singleColumn,
            nameFontSize: nameFontSize,
          ),
        );
      }).toList(),
    );
  }

  double _singleColumnNameFontSize(
    int count,
    double spacing,
    double cardScale,
    bool textEnlarged,
  ) {
    final base = MatchHistoryLayoutTokens.standardNameFontSize;
    // Users who enlarge system text already control the size.
    if (textEnlarged) return base * cardScale;

    final heightPerCard = (availableHeight - (count - 1) * spacing) / count;
    final extraHeight = heightPerCard -
        MatchHistoryLayoutTokens.singleColumnCardHeightBudget * cardScale;
    const startWidth = MatchHistoryLayoutTokens.nameGrowthStartWidth;
    const endWidth = MatchHistoryLayoutTokens.nameGrowthEndWidth;
    final widthProgress =
        ((screenWidth - startWidth) / (endWidth - startWidth)).clamp(0.0, 1.0);
    final maxFontSize = lerpDouble(
      MatchHistoryLayoutTokens.maxSingleColumnNameFontSize,
      MatchHistoryLayoutTokens.maxWideSingleColumnNameFontSize,
      widthProgress,
    )!;
    // Reserve three pixels of height per added font pixel for two name rows.
    final increase = (extraHeight / 3).clamp(
      0.0,
      (maxFontSize - base) * cardScale,
    );
    return base * cardScale + increase;
  }

  int _calculateFourPlayerMatchCount(Game game) {
    final targetIds = {
      game.teamA.player1.id,
      game.teamA.player2.id,
      game.teamB.player1.id,
      game.teamB.player2.id,
    };
    if (targetIds.length != 4) return 0;

    final targetSessions = allSessions ?? [session];
    var count = 0;
    for (final s in targetSessions) {
      if (s.index > session.index) continue;
      for (final g in s.games) {
        final gIds = {
          g.teamA.player1.id,
          g.teamA.player2.id,
          g.teamB.player1.id,
          g.teamB.player2.id,
        };
        if (gIds.length == 4 && gIds.containsAll(targetIds)) {
          count++;
        }
      }
    }
    return count;
  }

  int _calculateCrossAxisCount(int gameCount, double spacing) {
    if (gameCount <= 1 || screenWidth <= 0) return 1;

    if (screenWidth < MatchHistoryLayoutTokens.twoColumnBreakpoint) return 1;
    if (screenWidth < MatchHistoryLayoutTokens.threeColumnBreakpoint) {
      return min(gameCount, 2);
    }

    final double minCardWidth = _minCardWidth;
    final int maxColumns = min(gameCount, MatchHistoryLayoutTokens.maxColumns);

    for (int columns = maxColumns; columns >= 1; columns--) {
      if (_calculateCardWidth(columns, spacing) >= minCardWidth) {
        return columns;
      }
    }
    return 1;
  }

  double _calculateCardWidth(int crossAxisCount, double spacing) {
    final double totalSpacing = spacing * max(crossAxisCount - 1, 0);
    final double availableWidth = max(screenWidth - totalSpacing, 0);
    return availableWidth / crossAxisCount;
  }

  double get _minCardWidth {
    final double t = ((scale - 1.0) / 0.8).clamp(0.0, 1.0);
    return lerpDouble(
      MatchHistoryLayoutTokens.minCardWidthBase,
      MatchHistoryLayoutTokens.minCardWidthLarge,
      t,
    )!;
  }

  double get _maxCardWidth {
    final double t = ((scale - 1.0) / 0.8).clamp(0.0, 1.0);
    return lerpDouble(
      MatchHistoryLayoutTokens.maxCardWidthBase,
      MatchHistoryLayoutTokens.maxCardWidthLarge,
      t,
    )!;
  }

  void _logLayoutMetrics({
    required int gameCount,
    required int columns,
    required double cardWidth,
  }) {
    final bool shouldLog =
        screenWidth <= MatchHistoryLayoutTokens.extremeNarrowWidth ||
            screenWidth >= MatchHistoryLayoutTokens.extremeWideWidth;
    if (!shouldLog) return;

    assert(() {
      debugPrint(
        '[GamesArea] width=${screenWidth.toStringAsFixed(1)} '
        'games=$gameCount columns=$columns cardWidth=${cardWidth.toStringAsFixed(1)} '
        'scale=${scale.toStringAsFixed(2)}',
      );
      return true;
    }());
  }
}

class GameCard extends StatelessWidget {
  final int index;
  final Game game;
  final int fourPlayerCount;
  final PlayerStatsPool pool;
  final double scale;
  final Session session;
  final Player? selectedPlayer;
  final Function(Player) onPlayerTap;
  final Function(Player) onPlayerLongPress;
  final bool showPairInfo;
  final bool singleColumn;
  final double? nameFontSize;

  const GameCard({
    super.key,
    required this.index,
    required this.game,
    this.fourPlayerCount = 0,
    required this.pool,
    required this.scale,
    required this.session,
    required this.selectedPlayer,
    required this.onPlayerTap,
    required this.onPlayerLongPress,
    this.showPairInfo = true,
    this.singleColumn = false,
    this.nameFontSize,
  });

  @override
  Widget build(BuildContext context) {
    final bool isPortrait =
        MediaQuery.of(context).orientation == Orientation.portrait;

    final p1Stats =
        pool.all.where((p) => p.player.id == game.teamA.player1.id).firstOrNull;
    final pairCountA = p1Stats?.stats.partnerCounts[game.teamA.player2.id] ?? 0;
    final p2Stats =
        pool.all.where((p) => p.player.id == game.teamB.player1.id).firstOrNull;
    final pairCountB = p2Stats?.stats.partnerCounts[game.teamB.player2.id] ?? 0;

    final showSidePairInfo = isPortrait &&
        showPairInfo &&
        (!singleColumn || pairCountA > 0 || pairCountB > 0);

    return Card(
      margin: singleColumn ? const EdgeInsets.symmetric(vertical: 4) : null,
      elevation: 0,
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12 * scale),
        side: const BorderSide(color: AppColors.outline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeader(),
          Padding(
            padding: EdgeInsets.all(
                MatchHistoryLayoutTokens.cardBodyPadding * scale),
            child: Row(
              children: [
                if (showSidePairInfo)
                  _SidePairInfo(
                    count: pairCountA,
                    scale: scale,
                    alignment: Alignment.centerLeft,
                  ),
                Expanded(
                  child: TeamColumn(
                    team: game.teamA,
                    pairCount: pairCountA,
                    scale: scale,
                    selectedPlayer: selectedPlayer,
                    onPlayerTap: onPlayerTap,
                    onPlayerLongPress: onPlayerLongPress,
                    showPairInfo: showPairInfo && !isPortrait,
                    nameFontSize: nameFontSize,
                  ),
                ),
                _VSDivider(
                  scale: scale,
                  fourPlayerCount: fourPlayerCount,
                  compact: singleColumn,
                ),
                Expanded(
                  child: TeamColumn(
                    team: game.teamB,
                    pairCount: pairCountB,
                    scale: scale,
                    selectedPlayer: selectedPlayer,
                    onPlayerTap: onPlayerTap,
                    onPlayerLongPress: onPlayerLongPress,
                    showPairInfo: showPairInfo && !isPortrait,
                    nameFontSize: nameFontSize,
                  ),
                ),
                if (showSidePairInfo)
                  _SidePairInfo(
                    count: pairCountB,
                    scale: scale,
                    alignment: Alignment.centerRight,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 12 * scale,
        vertical: MatchHistoryLayoutTokens.cardHeaderVerticalPadding * scale,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.outline)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              '第${index + 1}コート',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 14 * scale,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          AppBadge(
            label: game.type.displayName,
            color: _getMatchTypeColor(game.type),
            scale: scale,
          ),
        ],
      ),
    );
  }
}

class _SidePairInfo extends StatelessWidget {
  final int count;
  final double scale;
  final Alignment alignment;

  const _SidePairInfo({
    required this.count,
    required this.scale,
    required this.alignment,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22 * scale,
      child: Align(
        alignment: alignment,
        child: count > 0
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: PairInfoLabel(
                  count: count,
                  scale: scale * 0.85,
                  showIcon: false,
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

class _VSDivider extends StatelessWidget {
  final double scale;
  final int fourPlayerCount;
  final bool compact;

  const _VSDivider({
    required this.scale,
    this.fourPlayerCount = 0,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: (compact ? 4 : 8) * scale),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'VS',
            style: TextStyle(
              fontSize: 14 * scale,
              fontWeight: FontWeight.w900,
              color: theme.colorScheme.outline.withValues(alpha: 0.4),
            ),
          ),
          if (fourPlayerCount > 0) ...[
            SizedBox(height: 2 * scale),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: 5 * scale,
                vertical: 1.5 * scale,
              ),
              decoration: BoxDecoration(
                color: fourPlayerCount > 1
                    ? Colors.orange.shade700
                    : theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(4 * scale),
                border: Border.all(
                  color: fourPlayerCount > 1
                      ? Colors.orange.shade900
                      : theme.colorScheme.outlineVariant,
                  width: 1,
                ),
              ),
              child: Text(
                '$fourPlayerCount',
                style: TextStyle(
                  fontSize: 10 * scale,
                  fontWeight: FontWeight.bold,
                  color: fourPlayerCount > 1
                      ? Colors.white
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          SizedBox(height: 2 * scale),
          Container(
            width: 1.5,
            height: MatchHistoryLayoutTokens.vsDividerHeightBase * scale,
            color: theme.colorScheme.outlineVariant,
          ),
        ],
      ),
    );
  }
}

class TeamColumn extends StatelessWidget {
  final Team team;
  final int pairCount;
  final double scale;
  final Player? selectedPlayer;
  final Function(Player) onPlayerTap;
  final Function(Player) onPlayerLongPress;
  final bool showPairInfo;
  final double? nameFontSize;

  const TeamColumn({
    super.key,
    required this.team,
    required this.pairCount,
    required this.scale,
    this.selectedPlayer,
    required this.onPlayerTap,
    required this.onPlayerLongPress,
    required this.showPairInfo,
    this.nameFontSize,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final availableWidth = constraints.maxWidth;
      return Column(
        children: [
          IntrinsicWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPlayerTag(team.player1, availableWidth),
                SizedBox(height: 4 * scale),
                _buildPlayerTag(team.player2, availableWidth),
              ],
            ),
          ),
          if (showPairInfo && pairCount > 0) ...[
            SizedBox(height: 4 * scale),
            PairInfoLabel(count: pairCount, scale: scale * 0.9),
          ],
        ],
      );
    });
  }

  Widget _buildPlayerTag(Player player, double maxWidth) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        PlayerTag(
          player: player,
          isSelected: selectedPlayer?.id == player.id,
          onTap: () => onPlayerTap(player),
          onLongPress: () => onPlayerLongPress(player),
          scale: scale,
          maxWidth: maxWidth,
          preferredFontSize: nameFontSize,
        ),
        if (player.isMustRest)
          Positioned(
            top: -4 * scale,
            right: -4 * scale,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 2)],
              ),
              child: Icon(Icons.coffee_outlined,
                  size: 14 * scale, color: Colors.brown),
            ),
          ),
      ],
    );
  }
}

class PlayerTag extends StatelessWidget {
  final Player player;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final double scale;
  final double maxWidth;
  final double? preferredFontSize;

  const PlayerTag({
    super.key,
    required this.player,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
    required this.scale,
    required this.maxWidth,
    this.preferredFontSize,
  });

  @override
  Widget build(BuildContext context) {
    final genderColor = GenderTheme.getColor(player.gender);

    final fontSize = preferredFontSize ??
        MatchHistoryLayoutTokens.standardNameFontSize *
            scale *
            _adaptivePlayerTextScale(maxWidth);
    final horizontalPadding =
        min((preferredFontSize == null ? 12 : 8) * scale, maxWidth / 2);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(8 * scale),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        constraints: BoxConstraints(
          minWidth: min(80 * scale, maxWidth),
          maxWidth: maxWidth,
          minHeight: MatchHistoryLayoutTokens.playerTagHeightBase * scale,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.selected
              : genderColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8 * scale),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : AppColors.outline,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            player.name,
            maxLines: 1,
            style: TextStyle(
              fontSize: fontSize,
              height: preferredFontSize == null ? null : 1.5,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
        ),
      ),
    );
  }

  double _adaptivePlayerTextScale(double width) {
    if (width <= MatchHistoryLayoutTokens.tightPlayerTagWidth) return 0.75;
    if (width <= MatchHistoryLayoutTokens.compactPlayerTagWidth) {
      return 0.85;
    }
    return 1.0;
  }
}

class RestingContainer extends StatelessWidget {
  final Session session;
  final PlayerStatsPool pool;
  final double scale;
  final double maxWidth;
  final String? selectedPlayerId;
  final Function(Player) onPlayerTap;
  final Function(Player) onPlayerLongPress;

  const RestingContainer({
    super.key,
    required this.session,
    required this.pool,
    required this.scale,
    required this.maxWidth,
    this.selectedPlayerId,
    required this.onPlayerTap,
    required this.onPlayerLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sortedResting = List<Player>.from(session.restingPlayers)
      ..sort((a, b) => a.gender == b.gender
          ? a.name.compareTo(b.name)
          : (a.gender == Gender.male ? -1 : 1));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
              top: BorderSide(
                  color: theme.colorScheme.outlineVariant, width: 1.5))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            Icon(Icons.bedtime_outlined,
                size: 16, color: theme.colorScheme.secondary),
            const SizedBox(width: 8),
            Text(
              '休憩中 (${session.restingPlayers.length}名)',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: theme.colorScheme.secondary),
            ),
            const SizedBox(width: 12),
            ...sortedResting.map((p) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: RestingChip(
                    player: p,
                    isSelected: selectedPlayerId == p.id,
                    consecutiveRests: pool.all
                        .firstWhere((ps) => ps.player.id == p.id)
                        .stats
                        .consecutiveRests,
                    isRestingByConstraint: p.excludedPartnerId != null &&
                        session.games.any((g) =>
                            g.teamA.containsPlayer(p.excludedPartnerId!) ||
                            g.teamB.containsPlayer(p.excludedPartnerId!)),
                    onTap: () => onPlayerTap(p),
                    onLongPress: () => onPlayerLongPress(p),
                    scale: scale,
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

class RestingChip extends StatelessWidget {
  final Player player;
  final bool isSelected;
  final int consecutiveRests;
  final bool isRestingByConstraint;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final double scale;

  const RestingChip({
    super.key,
    required this.player,
    required this.isSelected,
    required this.consecutiveRests,
    this.isRestingByConstraint = false,
    required this.onTap,
    required this.onLongPress,
    required this.scale,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = GenderTheme.getColor(player.gender);
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primaryContainer
              : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: isSelected
                  ? theme.colorScheme.primary
                  : color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (player.isEarlyDeparture) ...[
              Tooltip(
                message: '早退',
                child: Icon(Icons.exit_to_app,
                    size: 14, color: theme.colorScheme.error),
              ),
              const SizedBox(width: 4),
            ] else ...[
              if (player.isMustRest) ...[
                const Icon(Icons.coffee_outlined, size: 14, color: Colors.brown),
                const SizedBox(width: 4),
              ],
              if (isRestingByConstraint) ...[
                const Icon(Icons.child_care, size: 14, color: Colors.orange),
                const SizedBox(width: 4),
              ],
              if (consecutiveRests >= 2) ...[
                Icon(Icons.bedtime, size: 14, color: color),
                const SizedBox(width: 4),
                Text(
                  '$consecutiveRests',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                ),
                const SizedBox(width: 4),
              ],
            ],
            Text(
              player.name,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isSelected
                    ? theme.colorScheme.onPrimaryContainer
                    : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PairInfoLabel extends StatelessWidget {
  final int count;
  final double scale;
  final bool showIcon;

  const PairInfoLabel({
    super.key,
    required this.count,
    required this.scale,
    this.showIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    return AppBadge(
      label: '$count',
      color: count > 1 ? Colors.orange.shade700 : Colors.grey,
      icon: showIcon ? Icons.people_alt_outlined : null,
      scale: scale,
    );
  }
}

class MatchHistoryHeader extends StatelessWidget {
  final Session? session;
  final int total;
  final int? currentIndex;
  final Player? selectedPlayer;
  final Function(int) onIndexChange;
  final VoidCallback onCancelSwap;

  const MatchHistoryHeader({
    super.key,
    this.session,
    required this.total,
    this.currentIndex,
    this.selectedPlayer,
    required this.onIndexChange,
    required this.onCancelSwap,
  });

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final source = selectedPlayer;
    if (source != null) {
      return Row(children: [
        const Icon(Icons.swap_horiz, color: Colors.white, size: 28),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${source.name}さんの交代相手をタップ',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
        TextButton(
            onPressed: onCancelSwap,
            child: const Text('キャンセル', style: TextStyle(color: Colors.white))),
      ]);
    }
    if (session == null) {
      return const Text('HISTORY',
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2));
    }

    final index = currentIndex!;
    final isPastRound = index < total - 1;
    const latestLabel = '最新の試合へ';

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left, color: Colors.white),
          tooltip: '前の試合',
          onPressed: index > 0 ? () => onIndexChange(index - 1) : null,
        ),
        Flexible(
          child: InkWell(
            onTap: isPastRound ? () => onIndexChange(total - 1) : null,
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 48,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'MATCH ${session!.index}',
                      textScaler: textScaler,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      isPastRound ? latestLabel : '$total 試合中 ${index + 1} 試合目',
                      textScaler: textScaler,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: isPastRound ? Colors.white : Colors.white70,
                            decoration: isPastRound ? TextDecoration.underline : null,
                            decorationColor: Colors.white,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right, color: Colors.white),
          tooltip: '次の履歴',
          onPressed: isPastRound ? () => onIndexChange(index + 1) : null,
        ),
      ],
    );
  }
}

typedef MatchSettingsSelection = ({
  CourtSettings settings,
  AutoMatchRecommendation? recommendation,
  Set<String> specifiedRestIds,
});

class MatchSettingsDialog extends StatefulWidget {
  final SessionNotifier notifier;
  final bool isRecalc;
  final Session? currentSession;

  const MatchSettingsDialog({
    super.key,
    required this.notifier,
    required this.isRecalc,
    this.currentSession,
  });

  @override
  State<MatchSettingsDialog> createState() => _MatchSettingsDialogState();
}

class _MatchSettingsDialogState extends State<MatchSettingsDialog> {
  List<MatchType> types = [];
  List<MatchType> currentRecommendTypes = [];
  AutoMatchRecommendation? _recommendation;
  final _partnerRestChoices = <String, String>{};

  List<(Player, Player)> get _availablePartnerPairs {
    final players = {
      for (final entry in _recommendationPool.active.filterAvailable().all)
        entry.id: entry.player,
    };
    return [
      for (final player in players.values)
        if (players[player.excludedPartnerId] case final partner?)
          if (partner.excludedPartnerId == player.id &&
              player.id.compareTo(partner.id) < 0)
            (player, partner),
    ];
  }

  Set<String> get _specifiedRestIds => {
    for (final (first, second) in _availablePartnerPairs)
      if (_partnerRestChoices[first.id] case final choice?)
        if (choice == first.id || choice == second.id) choice,
  };

  bool loading = true;
  bool isAutoRecommendMode = false;
  int autoCourtCount = 3;
  AutoCourtPolicy autoCourtPolicy = AutoCourtPolicy.balance;
  RequirementResult? _requirementResult;
  final _autoMatchTypeService = const AutoMatchTypeService();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await widget.notifier.getCurrentSettings();
    if (!mounted) return;

    final initialTypes = (widget.isRecalc && widget.currentSession != null)
        ? widget.currentSession!.games.map((g) => g.type).toList()
        : List<MatchType>.from(s.matchTypes);

    setState(() {
      types = initialTypes;
      if (!(widget.isRecalc && widget.currentSession != null)) {
        autoCourtCount = s.autoCourtCount;
        autoCourtPolicy = s.autoCourtPolicy;
        isAutoRecommendMode = s.isAutoRecommendMode;
        if (isAutoRecommendMode) {
          _refreshAutoRecommendedTypes();
        }
      } else {
        isAutoRecommendMode = false;
      }
      loading = false;
    });

    _updateRequirement();
  }

  PlayerStatsPool get _recommendationPool {
    final session = widget.currentSession;
    return widget.isRecalc && session != null
        ? widget.notifier.getPlayerStatsPoolForRecalculation(session.index)
        : widget.notifier.playerStatsPool;
  }

  void _updateRequirement() {
    final selectedTypes = isAutoRecommendMode ? currentRecommendTypes : types;
    final pool = _recommendationPool;
    final previous = _recommendation;
    final recommendation = !isAutoRecommendMode
        ? null
        : previous != null && previous.matches(pool, selectedTypes)
            ? previous
            : _autoMatchTypeService.evaluate(
                pool, selectedTypes, forcedRestIds: _specifiedRestIds,
              );
    final res = _checkRequirements(selectedTypes, recommendation);

    setState(() {
      _recommendation = recommendation;
      _requirementResult = res;
    });
  }

  void _refreshAutoRecommendedTypes() {
    _recommendation = widget.isRecalc
        ? _autoMatchTypeService.recommend(
            _recommendationPool, autoCourtCount, autoCourtPolicy,
            forcedRestIds: _specifiedRestIds,
          )
        : widget.notifier.recommendAutoCourts(
            autoCourtCount, autoCourtPolicy, specifiedRestIds: _specifiedRestIds,
          );
    currentRecommendTypes = [...?_recommendation?.matchTypes];
  }

  bool _checkRequirementWithAddType(MatchType type) {
    final selectedTypes = isAutoRecommendMode ? currentRecommendTypes : types;
    final newTypes = [...selectedTypes, type];
    final forcedRestIds = _specifiedRestIds;
    return isAutoRecommendMode || forcedRestIds.isNotEmpty
        ? _autoMatchTypeService.evaluate(
              _recommendationPool, newTypes, forcedRestIds: forcedRestIds,
            ) != null
        : widget.notifier.checkRequirements(newTypes).canGenerate;
  }

  RequirementResult _checkRequirements(
    List<MatchType> matchTypes,
    AutoMatchRecommendation? recommendation,
  ) {
    if (recommendation != null) {
      return RequirementResult(
        canGenerate: true,
        predictedRestPlayerNames: recommendation.restrictedRestPlayerNames,
      );
    }
    final specifiedRestIds = _specifiedRestIds;
    if (!isAutoRecommendMode && specifiedRestIds.isNotEmpty && matchTypes.isNotEmpty) {
      final evaluated = _autoMatchTypeService.evaluate(
        _recommendationPool, matchTypes, forcedRestIds: specifiedRestIds,
      );
      return evaluated == null
          ? const RequirementResult(
              canGenerate: false,
              errorMessage: '休むメンバーを切り替えるか、種目を変更してください。',
            )
          : RequirementResult(
              canGenerate: true,
              predictedRestPlayerNames: evaluated.restrictedRestPlayerNames,
            );
    }
    final result = widget.notifier.checkRequirements(matchTypes);
    if (!isAutoRecommendMode || matchTypes.isEmpty) return result;
    return result.canGenerate
        ? const RequirementResult(
            canGenerate: false,
            errorMessage: '現在の出場条件で試合を作成できません。',
          )
        : result;
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const SizedBox.shrink();
    final res =
        _requirementResult ?? const RequirementResult(canGenerate: true);
    final theme = Theme.of(context);
    final selectedTypes = isAutoRecommendMode ? currentRecommendTypes : types;
    final dialogWidth = min(MediaQuery.of(context).size.width * 0.92, 560.0);

    return AlertDialog(
      title: const Text('MATCH SETTINGS',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
      content: SizedBox(
        width: dialogWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildGenderStatsHeader(),
              const SizedBox(height: 20),
              const Divider(),
              _buildModeToggle(),
              if (_availablePartnerPairs.isNotEmpty)
                _buildPartnerRestButton(res),
              const SizedBox(height: 20),
              if (isAutoRecommendMode)
                _buildAutoSettingsSection()
              else
                _buildManualSettingsSection(),
              _buildRequirementMessage(res, selectedTypes, theme),
            ],
          ),
        ),
      ),
      actions: [
        AppActionButton(
            label: 'キャンセル',
            onPressed: () => Navigator.pop(context),
            isPrimary: false),
        AppActionButton(
          label: 'スタート',
          color: AppColors.primary,
          onPressed: !res.canGenerate || selectedTypes.isEmpty
              ? null
              : () => Navigator.pop(
                    context,
                    (
                      settings: CourtSettings(
                        List.unmodifiable(selectedTypes),
                        autoCourtCount: autoCourtCount,
                        autoCourtPolicy: autoCourtPolicy,
                        isAutoRecommendMode: isAutoRecommendMode,
                      ),
                      recommendation: _recommendation,
                      specifiedRestIds: _specifiedRestIds,
                    ),
                  ),
          isPrimary: true,
        ),
      ],
    );
  }

  Widget _buildGenderStatsHeader() {
    final pool = widget.notifier.playerStatsPool;
    final selectedTypes = isAutoRecommendMode ? currentRecommendTypes : types;

    final maleMatchCount = selectedTypes.requiredPlayerCount(isMale: true);
    final femaleMatchCount = selectedTypes.requiredPlayerCount(isMale: false);

    final recommendation = _recommendation;
    final maleCount = recommendation?.maleCount ?? pool.activeMales.length;
    final femaleCount = recommendation?.femaleCount ?? pool.activeFemales.length;
    final maleAvg = recommendation == null
        ? pool.activeMales.averageMatches +
            (maleCount > 0 ? maleMatchCount / maleCount : 0)
        : recommendation.projectedMaleAverage ?? 0.0;
    final femaleAvg = recommendation == null
        ? pool.activeFemales.averageMatches +
            (femaleCount > 0 ? femaleMatchCount / femaleCount : 0)
        : recommendation.projectedFemaleAverage ?? 0.0;

    return Column(
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _CompactBadge(
            icon: Icons.male,
            label: '$maleCount 名 (${maleAvg.toStringAsFixed(1)}回/人)',
            color: Colors.blue.shade700,
          ),
          const SizedBox(width: 6),
          _CompactBadge(
            icon: Icons.female,
            label: '$femaleCount 名 (${femaleAvg.toStringAsFixed(1)}回/人)',
            color: Colors.pink.shade600,
          ),
        ]),
      ],
    );
  }

  Widget _buildModeToggle() {
    return SegmentedButton<bool>(
      segments: const [
        ButtonSegment(
            value: true, label: Text('自動'), icon: Icon(Icons.auto_awesome)),
        ButtonSegment(
            value: false, label: Text('手動'), icon: Icon(Icons.touch_app))
      ],
      selected: {isAutoRecommendMode},
      onSelectionChanged: (val) => setState(() {
        isAutoRecommendMode = val.first;
        if (isAutoRecommendMode) {
          _refreshAutoRecommendedTypes();
        }
        _updateRequirement();
      }),
    );
  }

  Widget _buildRequirementMessage(
      RequirementResult res, List<MatchType> selectedTypes, ThemeData theme) {
    if (selectedTypes.isEmpty) return const SizedBox.shrink();

    if (!res.canGenerate) {
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Text(
          res.errorMessage ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: theme.colorScheme.error,
              fontWeight: FontWeight.bold,
              fontSize: 13),
        ),
      );
    }

    if (res.predictedRestPlayerNames.isNotEmpty && _availablePartnerPairs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Text(
          '同時出場制限による選外候補:\n${res.predictedRestPlayerNames.join(', ')}',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: theme.colorScheme.primary,
              fontSize: 12,
              fontWeight: FontWeight.bold),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildAutoSettingsSection() {
    return Column(children: [
      _buildCourtCountDropdown(),
      const SizedBox(height: 12),
      const SizedBox(height: 8),
      _buildPolicySelector(),
      const SizedBox(height: 16),
      _MatchTypeSelector(
        selectedTypes: currentRecommendTypes,
        onAdd: (type) {
          setState(() {
            currentRecommendTypes.add(type);
            _updateRequirement();
          });
        },
        onRemove: (index) {
          setState(() {
            currentRecommendTypes.removeAt(index);
            _updateRequirement();
          });
        },
        checkRequirement: _checkRequirementWithAddType,
      ),
    ]);
  }

  Widget _buildPartnerRestButton(RequirementResult result) {
    final names = result.predictedRestPlayerNames.isNotEmpty
        ? result.predictedRestPlayerNames
        : [
            for (final (first, second) in _availablePartnerPairs)
              for (final player in [first, second])
                if (_specifiedRestIds.contains(player.id)) player.name,
          ];
    return TextButton.icon(
      onPressed: _showPartnerRestChoices,
      icon: const Icon(Icons.edit_outlined, size: 16),
      label: Text(
        names.isEmpty
            ? '休む側を選ぶ'
            : '同時出場制限による選外候補:\n${names.join(', ')}',
        textAlign: TextAlign.center,
      ),
    );
  }

  Future<void> _showPartnerRestChoices() async {
    final pairs = _availablePartnerPairs;
    final specified = _specifiedRestIds;
    final choices = {
      for (final (first, second) in pairs)
        if (specified.contains(first.id))
          first.id: first.id
        else if (specified.contains(second.id))
          first.id: second.id,
    };
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('今回休むメンバー'),
          scrollable: true,
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (first, second) in pairs) ...[
                  Text('${first.name}・${second.name}'),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: choices[first.id] ?? '',
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('自動で決める'),
                      ),
                      for (final player in [first, second])
                        DropdownMenuItem(
                          value: player.id,
                          child: Text('${player.name}が休む',
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (choice) {
                      if (choice == null) return;
                      setDialogState(() {
                        if (choice.isEmpty) {
                          choices.remove(first.id);
                        } else {
                          choices[first.id] = choice;
                        }
                      });
                    },
                  ),
                ],
                TextButton(
                  onPressed: choices.isEmpty
                      ? null
                      : () => setDialogState(choices.clear),
                  child: const Text('休憩指定をリセット'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('適用'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    _partnerRestChoices
      ..clear()
      ..addAll(choices);
    if (isAutoRecommendMode) _refreshAutoRecommendedTypes();
    _updateRequirement();
  }

  Widget _buildManualSettingsSection() {
    return _MatchTypeSelector(
      selectedTypes: types,
      onAdd: (type) {
        setState(() {
          types.add(type);
          _updateRequirement();
        });
      },
      onRemove: (index) {
        setState(() {
          types.removeAt(index);
          _updateRequirement();
        });
      },
      checkRequirement: _checkRequirementWithAddType,
    );
  }

  Widget _buildCourtCountDropdown() {
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      const Text('コート数', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(width: 16),
      DropdownButton<int>(
        value: autoCourtCount,
        items: List.generate(6, (i) => i + 1)
            .map((c) => DropdownMenuItem(value: c, child: Text('$c 面')))
            .toList(),
        onChanged: (v) {
          if (v == null) return;
          setState(() {
            autoCourtCount = v;
            if (isAutoRecommendMode) {
              _refreshAutoRecommendedTypes();
            }
            _updateRequirement();
          });
        },
      ),
    ]);
  }

  Widget _buildPolicySelector() {
    return SegmentedButton<AutoCourtPolicy>(
      segments: AutoCourtPolicy.values
          .map((p) => ButtonSegment(value: p, label: Text(p.displayName)))
          .toList(),
      selected: {autoCourtPolicy},
      onSelectionChanged: (val) => setState(() {
        autoCourtPolicy = val.first;
        if (isAutoRecommendMode) {
          _refreshAutoRecommendedTypes();
        }
        _updateRequirement();
      }),
    );
  }
}

class _MatchTypeSelector extends StatelessWidget {
  final List<MatchType> selectedTypes;
  final Function(MatchType) onAdd;
  final Function(int) onRemove;
  final bool Function(MatchType) checkRequirement;

  const _MatchTypeSelector({
    required this.selectedTypes,
    required this.onAdd,
    required this.onRemove,
    required this.checkRequirement,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text('形式を選択', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: MatchType.values
              .map((type) => _buildAddChip(context, type))
              .toList(),
        ),
        const SizedBox(height: 20),
        if (selectedTypes.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: selectedTypes
                .asMap()
                .entries
                .map((e) => _buildSelectedChip(context, e.key, e.value))
                .toList(),
          ),
      ],
    );
  }

  Widget _buildAddChip(BuildContext context, MatchType type) {
    return ActionChip(
      label: Text(type.displayName,
          style: const TextStyle(fontWeight: FontWeight.bold)),
      onPressed: checkRequirement(type) ? () => onAdd(type) : null,
      avatar:
          Icon(Icons.add, size: 18, color: _getMatchTypeColor(type)),
      side: BorderSide(color: _getMatchTypeColor(type)),
    );
  }

  Widget _buildSelectedChip(BuildContext context, int index, MatchType type) {
    return InputChip(
      label: Text(type.displayName,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold)),
      onDeleted: () => onRemove(index),
      deleteIconColor: Colors.white,
      backgroundColor: _getMatchTypeColor(type),
      side: BorderSide.none,
    );
  }
}

class _CompactBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _CompactBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
                color: color, fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
