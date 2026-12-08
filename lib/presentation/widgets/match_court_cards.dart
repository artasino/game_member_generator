part of 'match_history_widgets.dart';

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
  static const double threeCourtBreakpoint = 1000;
  // Includes the header, two names, the pair count, padding and margins.
  static const double threeCourtHeightBudget = 165;
  static const double maxThreeCourtNameFontSize = 30;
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
        MediaQuery.orientationOf(context) == Orientation.portrait && count <= 3;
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
    final horizontalThreeCourts = count == 3 && cross == 3;
    final threeCourtHeight =
        MatchHistoryLayoutTokens.threeCourtHeightBudget * cardScale;
    final verticalSpacing = horizontalThreeCourts && availableHeight > 0
        ? (1 - (threeCourtHeight - availableHeight) / (24 * cardScale))
            .clamp(0.5, 1.0)
        : 1.0;
    final nameFontSize = singleColumn && count > 0
        ? _singleColumnNameFontSize(rows, runSpacing, cardScale, textEnlarged)
        : horizontalThreeCourts &&
                !textEnlarged &&
                availableHeight > threeCourtHeight
            ? (MatchHistoryLayoutTokens.standardNameFontSize * cardScale +
                    (availableHeight - threeCourtHeight) / 3)
                .clamp(
                0.0,
                MatchHistoryLayoutTokens.maxThreeCourtNameFontSize * cardScale,
              )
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
            verticalSpacing: verticalSpacing,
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
    final threeColumnBreakpoint = gameCount == 3
        ? MatchHistoryLayoutTokens.threeCourtBreakpoint
        : MatchHistoryLayoutTokens.threeColumnBreakpoint;
    if (screenWidth < threeColumnBreakpoint) {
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
  final double verticalSpacing;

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
    this.verticalSpacing = 1,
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
            padding: EdgeInsets.symmetric(
              horizontal: MatchHistoryLayoutTokens.cardBodyPadding * scale,
              vertical: MatchHistoryLayoutTokens.cardBodyPadding *
                  scale *
                  verticalSpacing,
            ),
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
                    verticalSpacing: verticalSpacing,
                  ),
                ),
                _VSDivider(
                  scale: scale,
                  fourPlayerCount: fourPlayerCount,
                  compact: singleColumn,
                  verticalSpacing: verticalSpacing,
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
                    verticalSpacing: verticalSpacing,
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
        vertical: MatchHistoryLayoutTokens.cardHeaderVerticalPadding *
            scale *
            verticalSpacing,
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
  final double verticalSpacing;

  const _VSDivider({
    required this.scale,
    this.fourPlayerCount = 0,
    required this.compact,
    required this.verticalSpacing,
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
            height: MatchHistoryLayoutTokens.vsDividerHeightBase *
                scale *
                verticalSpacing,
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
  final double verticalSpacing;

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
    this.verticalSpacing = 1,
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
                SizedBox(height: 4 * scale * verticalSpacing),
                _buildPlayerTag(team.player2, availableWidth),
              ],
            ),
          ),
          if (showPairInfo && pairCount > 0) ...[
            SizedBox(height: 4 * scale * verticalSpacing),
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
              : genderColor.withValues(alpha: _previewBgAlpha),
          borderRadius: BorderRadius.circular(8 * scale),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : (_previewBorderWidth > 1 ? genderColor : AppColors.outline),
            width: isSelected
                ? max(2.0, _previewBorderWidth + 1) * scale
                : _previewBorderWidth * scale,
          ),
        ),
        child: _FittedName(
          name: player.name,
          style: TextStyle(
            fontSize: fontSize,
            height: preferredFontSize == null ? null : 1.5,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
          minFontSize: _previewMinRatio >= 1
              ? 0
              : max(fontSize * _previewMinRatio, 14.0),
          availableWidth: maxWidth -
              horizontalPadding * 2 -
              (isSelected
                      ? max(2.0, _previewBorderWidth + 1)
                      : _previewBorderWidth) *
                  scale *
                  2,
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

final _previewStyle = Uri.base.queryParameters['tag'] ?? 'a';
final _previewBgAlpha = _previewStyle == 'c'
    ? 0.28
    : _previewStyle == 'b'
        ? 0.18
        : 0.1;
final double _previewBorderWidth = _previewStyle == 'c'
    ? 3
    : _previewStyle == 'b'
        ? 2
        : 1;
final double _previewMinRatio =
    double.parse(Uri.base.queryParameters['minr'] ?? '1');

/// 選手名を枠の幅に合わせて縮める。[minFontSize] より小さくはせず、
/// それでも収まらない分は省略記号で切る。
class _FittedName extends StatelessWidget {
  final String name;
  final TextStyle style;
  final double minFontSize;
  final double availableWidth;

  const _FittedName({
    required this.name,
    required this.style,
    required this.minFontSize,
    required this.availableWidth,
  });

  @override
  Widget build(BuildContext context) {
    final text = Text(
      name,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final baseSize = style.fontSize!;
    if (minFontSize <= 0 || minFontSize >= baseSize) {
      return FittedBox(fit: BoxFit.scaleDown, child: text);
    }
    // 元の大きさで描いた名前を、最大 baseSize / minFontSize 倍まで縮める。
    // その幅にも収まらない分は Text が省略記号で切る。
    // 札の幅を揃える処理が内在サイズを使うため、LayoutBuilder は使わない。
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: max(0.0, availableWidth) * baseSize / minFontSize,
        ),
        child: text,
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
