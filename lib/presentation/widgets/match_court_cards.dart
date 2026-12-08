part of 'match_history_widgets.dart';

class MatchHistoryLayoutTokens {
  const MatchHistoryLayoutTokens._();

  static const double standardNameFontSize = 20;
  static const double playerTagHeightBase = 32.0;
  static const double gameCardSpacing = 12.0;
}

/// 試合形式に応じたテーマカラーを取得
Color _getMatchTypeColor(MatchType type) {
  return switch (type) {
    MatchType.maleDoubles => AppColors.male,
    MatchType.femaleDoubles => AppColors.female,
    MatchType.mixedDoubles => AppColors.mixedDoubles,
    MatchType.fixedDoubles => AppColors.fixedDoubles,
  };
}

/// カードの見出しと VS の行の高さ（文字の大きさに対する倍率）。
const double _lineHeight = 1.2;

/// 名前の札の行の高さ（文字の大きさに対する倍率）。
/// 札の上下の余白を詰め、同じ高さで名前を大きく見せる。
const double _nameLineHeight = 1.25;

/// ペアを組んだ回数を出す場所。
enum PairInfoPlacement {
  /// 出さない。
  none,

  /// チームの左右（縦向きの画面）。
  side,

  /// チームの下（横向きの画面）。
  below,
}

/// 名前の文字の大きさ（画面上の大きさ）から、コートカードの各部の寸法を決める。
///
/// 試合画面は体育館で離れて見るため、使える広さの中で名前がいちばん大きく
/// なる並べ方と文字の大きさを [CourtLayout.compute] で選ぶ。
class CourtCardMetrics {
  /// 名前の文字の画面上の大きさ（端末の文字サイズ設定を含む）。
  final double nameSize;

  /// 余白の倍率。
  final double scale;

  /// 端末の文字サイズ設定の倍率。
  final double textScale;

  /// 1列に並べるか。
  final bool singleColumn;

  /// ペアを組んだ回数を出す場所。
  final PairInfoPlacement pairInfo;

  const CourtCardMetrics({
    required this.nameSize,
    required this.scale,
    required this.textScale,
    required this.singleColumn,
    this.pairInfo = PairInfoPlacement.side,
  });

  /// [Text] に渡す名前の fontSize。
  double get nameFontSize => nameSize / textScale;

  /// コート名・VS・回数の表示の画面上の大きさ。
  double get labelSize => max(14 * scale, nameSize * 0.4);
  double get labelFontSize => labelSize / textScale;

  /// コート名の横の印（試合形式・回数）の文字の画面上の大きさ。
  double get badgeSize => labelSize * 0.8;
  double get badgeFontSize => badgeSize / textScale;
  double get badgeVerticalPadding => labelSize * 0.15;
  static const double badgeBorder = 1.5;
  double get badgeHeight =>
      badgeSize * _lineHeight + badgeVerticalPadding * 2 + badgeBorder * 2;

  double get tagBorder => _tagBorderWidth * scale;
  double get tagHorizontalPadding => 8 * scale;
  double get tagHeight => max(
        MatchHistoryLayoutTokens.playerTagHeightBase * scale,
        nameSize * _nameLineHeight + tagBorder * 2,
      );
  double get tagGap => max(4 * scale, nameSize * 0.15);
  double get teamHeight => tagHeight * 2 + tagGap;

  /// 回数の印（ペアの回数・同じ4人の回数）の文字の画面上の大きさ。
  double get countSize => labelSize * 0.75;
  double get countFontSize => countSize / textScale;
  double get countVerticalPadding => countSize * 0.15;
  double get countHeight =>
      countSize * _lineHeight + countVerticalPadding * 2 + badgeBorder * 2;
  double get countGap => 2 * scale;

  /// チームの左右に置く、ペアの回数の欄の幅。
  double get sidePairWidth =>
      pairInfo == PairInfoPlacement.side ? max(22 * scale, countSize * 1.9) : 0;

  /// 名前2人分と、その下のペアの回数を合わせた高さ。
  double get teamBlockHeight =>
      teamHeight +
      (pairInfo == PairInfoPlacement.below ? tagGap + countHeight : 0);

  double get headerVerticalPadding => 4 * scale;

  /// 見出しの下線の太さ。
  static const double headerBorder = 1;
  double get headerHeight =>
      max(labelSize * _lineHeight, badgeHeight) +
      headerVerticalPadding * 2 +
      headerBorder;
  double get bodyPadding => 8 * scale;

  double get vsHorizontalPadding => 8 * scale;
  double get vsWidth =>
      vsHorizontalPadding * 2 + max(labelSize * 1.4, countSize * 1.9);
  double get vsTextHeight => labelSize * _lineHeight;

  /// カード1枚の高さ。
  double get cardHeight => headerHeight + bodyPadding * 2 + teamBlockHeight;

  /// カードの幅から、1チームの列の幅を求める。
  double teamWidth(double cardWidth) =>
      (cardWidth - bodyPadding * 2 - vsWidth - sidePairWidth * 2) / 2;
}

/// コートの並べ方（列数）と名前の大きさ。
class CourtLayout {
  /// この文字数の名前が、縮めずに札に収まる大きさまでにする（既定）。
  static const double typicalNameLength = 4;

  /// 名前の幅の見積もりの上限と下限（全角の文字数）。
  /// 上限より長い名前は、札の中で縮めて見せる。
  static const double maxNameLength = 4;
  static const double minNameLength = 2;

  /// 名前の幅を全角の文字数で見積もる。半角の英数字や空白は全角の6割とする。
  static double nameWidthUnits(String name) {
    var units = 0.0;
    for (final rune in name.trim().runes) {
      final halfWidth = rune < 0x2E80 || (rune >= 0xFF61 && rune <= 0xFF9F);
      units += halfWidth ? 0.6 : 1.0;
    }
    return units;
  }

  /// 試合に出る全員の名前から、札の幅の見積もりに使う文字数を決める。
  /// 全員の名前が短ければ、その分だけ名前を大きくできる。
  static double nameLengthFor(Iterable<String> names) {
    var longest = 0.0;
    for (final name in names) {
      longest = max(longest, nameWidthUnits(name));
    }
    return longest.clamp(minNameLength, maxNameLength);
  }

  /// 高さが足りず、この大きさ未満になるときはスクロールで見せる。
  static const double minNameSize = 14;
  static const double maxNameSize = 120;

  /// 高さが分からないときの名前の大きさ（従来の標準）。
  static const double unboundedNameSize = 26;
  static const double maxCardWidth = 1000;

  final int columns;
  final double cardWidth;
  final CourtCardMetrics metrics;

  const CourtLayout({
    required this.columns,
    required this.cardWidth,
    required this.metrics,
  });

  static CourtLayout compute({
    required int count,
    required double width,
    required double height,
    required double scale,
    required double textScale,
    required double spacing,
    PairInfoPlacement pairInfo = PairInfoPlacement.side,
    double nameLength = typicalNameLength,
  }) {
    if (count <= 0 || width <= 0) {
      return CourtLayout(
        columns: 1,
        cardWidth: max(width, 0),
        metrics: CourtCardMetrics(
          nameSize:
              MatchHistoryLayoutTokens.standardNameFontSize * scale * textScale,
          scale: scale,
          textScale: textScale,
          singleColumn: true,
          pairInfo: pairInfo,
        ),
      );
    }

    CourtLayout candidate(int columns, {required bool useHeight}) {
      final rows = (count / columns).ceil();
      final cardWidth = min(
        (width - spacing * (columns - 1)) / columns,
        maxCardWidth * scale,
      );
      // 描画時の端数のずれを見込んで、1行あたり1pxの余裕を取る。
      final cardHeight = (height - spacing * (rows - 1)) / rows - 1;
      CourtCardMetrics metricsFor(double size) => CourtCardMetrics(
            nameSize: size,
            scale: scale,
            textScale: textScale,
            singleColumn: columns == 1,
            pairInfo: pairInfo,
          );
      bool fitsWidth(double size) {
        final m = metricsFor(size);
        final inner =
            m.teamWidth(cardWidth) - (m.tagHorizontalPadding + m.tagBorder) * 2;
        return inner >= size * nameLength;
      }

      bool fits(double size) =>
          fitsWidth(size) &&
          (!useHeight || metricsFor(size).cardHeight <= cardHeight);

      final upper = useHeight ? maxNameSize : unboundedNameSize * scale;
      var low = 0.0;
      var high = upper;
      if (fits(high)) {
        low = high;
      } else {
        for (var i = 0; i < 30; i++) {
          final mid = (low + high) / 2;
          if (fits(mid)) {
            low = mid;
          } else {
            high = mid;
          }
        }
      }
      return CourtLayout(
        columns: columns,
        cardWidth: cardWidth,
        metrics: metricsFor(low),
      );
    }

    final useHeight = height > 0 && height.isFinite;
    final maxColumns = min(count, 4);
    CourtLayout? best;
    for (var columns = 1; columns <= maxColumns; columns++) {
      final layout = candidate(columns, useHeight: useHeight);
      if (best == null ||
          layout.metrics.nameSize > best.metrics.nameSize + 0.5) {
        best = layout;
      }
    }
    if (useHeight && best!.metrics.nameSize < minNameSize * scale) {
      // 高さが足りない。読める大きさを保ち、縦にスクロールして見せる。
      final scrolled = candidate(1, useHeight: false);
      final size = min(
        scrolled.metrics.nameSize,
        max(minNameSize * scale, MatchHistoryLayoutTokens.standardNameFontSize),
      );
      best = CourtLayout(
        columns: 1,
        cardWidth: scrolled.cardWidth,
        metrics: CourtCardMetrics(
          nameSize: size,
          scale: scale,
          textScale: textScale,
          singleColumn: true,
          pairInfo: pairInfo,
        ),
      );
    }
    return best!;
  }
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
    final spacing = MatchHistoryLayoutTokens.gameCardSpacing * scale;
    final textScale = MediaQuery.textScalerOf(context).scale(100) / 100;
    final layout = CourtLayout.compute(
      count: session.games.length,
      width: screenWidth,
      height: availableHeight,
      scale: scale,
      textScale: textScale,
      spacing: spacing,
      pairInfo: !showPairInfo
          ? PairInfoPlacement.none
          : MediaQuery.orientationOf(context) == Orientation.portrait
              ? PairInfoPlacement.side
              : PairInfoPlacement.below,
      nameLength: CourtLayout.nameLengthFor(session.games.expand((g) => [
            g.teamA.player1.name,
            g.teamA.player2.name,
            g.teamB.player1.name,
            g.teamB.player2.name,
          ])),
    );

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      alignment: WrapAlignment.center,
      children: session.games.asMap().entries.map((e) {
        final game = e.value;
        return SizedBox(
          width: layout.cardWidth.clamp(0, screenWidth),
          child: GameCard(
            index: e.key,
            game: game,
            fourPlayerCount: _calculateFourPlayerMatchCount(game),
            pool: pool,
            scale: scale,
            metrics: layout.metrics,
            session: session,
            selectedPlayer: selectedPlayer,
            onPlayerTap: onPlayerTap,
            onPlayerLongPress: onPlayerLongPress,
            showPairInfo: showPairInfo,
          ),
        );
      }).toList(),
    );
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
}

class GameCard extends StatelessWidget {
  final int index;
  final Game game;

  /// この試合を含めて、同じ4人で試合をした回数。
  final int fourPlayerCount;
  final PlayerStatsPool pool;
  final double scale;
  final CourtCardMetrics metrics;
  final Session session;
  final Player? selectedPlayer;
  final Function(Player) onPlayerTap;
  final Function(Player) onPlayerLongPress;
  final bool showPairInfo;

  const GameCard({
    super.key,
    required this.index,
    required this.game,
    this.fourPlayerCount = 0,
    required this.pool,
    required this.scale,
    required this.metrics,
    required this.session,
    required this.selectedPlayer,
    required this.onPlayerTap,
    required this.onPlayerLongPress,
    this.showPairInfo = true,
  });

  bool get singleColumn => metrics.singleColumn;
  double get nameFontSize => metrics.nameFontSize;

  int _pairCount(Team team) =>
      pool.all
          .where((p) => p.player.id == team.player1.id)
          .firstOrNull
          ?.stats
          .partnerCounts[team.player2.id] ??
      0;

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    return Card(
      margin: EdgeInsets.zero,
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
            padding: EdgeInsets.all(m.bodyPadding),
            child: Row(
              children: [
                if (m.pairInfo == PairInfoPlacement.side)
                  _SidePairInfo(
                    count: _pairCount(game.teamA),
                    metrics: m,
                    alignment: Alignment.centerLeft,
                  ),
                Expanded(child: _buildTeam(game.teamA)),
                _VSDivider(metrics: m, fourPlayerCount: fourPlayerCount),
                Expanded(child: _buildTeam(game.teamB)),
                if (m.pairInfo == PairInfoPlacement.side)
                  _SidePairInfo(
                    count: _pairCount(game.teamB),
                    metrics: m,
                    alignment: Alignment.centerRight,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeam(Team team) {
    final column = TeamColumn(
      team: team,
      metrics: metrics,
      selectedPlayer: selectedPlayer,
      onPlayerTap: onPlayerTap,
      onPlayerLongPress: onPlayerLongPress,
    );
    if (metrics.pairInfo != PairInfoPlacement.below) return column;
    final count = _pairCount(team);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        column,
        SizedBox(height: metrics.tagGap),
        SizedBox(
          height: metrics.countHeight,
          child: count > 0
              ? _CountBadge(count: count, metrics: metrics, showIcon: true)
              : null,
        ),
      ],
    );
  }

  Widget _buildHeader() {
    final m = metrics;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 12 * scale,
        vertical: m.headerVerticalPadding,
      ),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.outline,
            width: CourtCardMetrics.headerBorder,
          ),
        ),
      ),
      child: Row(
        children: [
          Flexible(
            flex: 1000,
            child: Text(
              '第${index + 1}コート',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.text,
                fontSize: m.labelFontSize,
                height: _lineHeight,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Spacer(),
          const SizedBox(width: 8),
          Tooltip(
            message: game.type.japaneseName,
            child: _HeaderBadge(
              label: game.type.displayName,
              color: _getMatchTypeColor(game.type),
              metrics: m,
            ),
          ),
        ],
      ),
    );
  }
}

/// コート名の横に置く小さな印。高さを [CourtCardMetrics.badgeHeight] にそろえる。
class _HeaderBadge extends StatelessWidget {
  final String label;
  final Color color;
  final CourtCardMetrics metrics;

  const _HeaderBadge({
    required this.label,
    required this.color,
    required this.metrics,
  });

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: m.badgeSize * 0.6,
        vertical: m.badgeVerticalPadding,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(m.badgeSize * 0.5),
        border: Border.all(
          color: color.withValues(alpha: 0.4),
          width: CourtCardMetrics.badgeBorder,
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontSize: m.badgeFontSize,
          height: _lineHeight,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }
}

/// ペアを組んだ回数の印（この試合を含む）。1回目は灰色、2回目以上はオレンジ。
class _CountBadge extends StatelessWidget {
  final int count;
  final CourtCardMetrics metrics;
  final bool showIcon;

  const _CountBadge({
    required this.count,
    required this.metrics,
    this.showIcon = false,
  });

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final color = count > 1 ? AppColors.repeat : AppColors.firstTime;
    return Tooltip(
      message: 'このペアで組んだ回数（この試合を含む）',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: m.countSize * 0.5,
          vertical: m.countVerticalPadding,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(m.countSize * 0.4),
          border: Border.all(
            color: color.withValues(alpha: 0.4),
            width: CourtCardMetrics.badgeBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showIcon) ...[
              Icon(Icons.people_alt_outlined,
                  size: m.countSize * _lineHeight, color: color),
              SizedBox(width: m.countSize * 0.3),
            ],
            Text(
              '$count',
              maxLines: 1,
              style: TextStyle(
                fontSize: m.countFontSize,
                height: _lineHeight,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidePairInfo extends StatelessWidget {
  final int count;
  final CourtCardMetrics metrics;
  final Alignment alignment;

  const _SidePairInfo({
    required this.count,
    required this.metrics,
    required this.alignment,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: metrics.sidePairWidth,
      child: Align(
        alignment: alignment,
        child: count > 0
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: _CountBadge(count: count, metrics: metrics),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

class _VSDivider extends StatelessWidget {
  final CourtCardMetrics metrics;

  /// この試合を含めて、同じ4人で試合をした回数。
  final int fourPlayerCount;

  const _VSDivider({required this.metrics, required this.fourPlayerCount});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = metrics;
    final repeated = fourPlayerCount > 1;
    final badgeHeight =
        fourPlayerCount > 0 ? m.countGap * 2 + m.countHeight : 0.0;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: m.vsHorizontalPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'VS',
            style: TextStyle(
              fontSize: m.labelFontSize,
              height: _lineHeight,
              fontWeight: FontWeight.w900,
              color: theme.colorScheme.outline.withValues(alpha: 0.4),
            ),
          ),
          if (fourPlayerCount > 0) ...[
            SizedBox(height: m.countGap),
            Tooltip(
              message: '同じ4人で試合をした回数（この試合を含む）',
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: m.countSize * 0.45,
                  vertical: m.countVerticalPadding,
                ),
                decoration: BoxDecoration(
                  color: repeated
                      ? AppColors.repeat
                      : theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(m.countSize * 0.35),
                  border: Border.all(
                    color: repeated
                        ? AppColors.repeatStrong
                        : theme.colorScheme.outlineVariant,
                    width: CourtCardMetrics.badgeBorder,
                  ),
                ),
                child: Text(
                  '$fourPlayerCount',
                  style: TextStyle(
                    fontSize: m.countFontSize,
                    height: _lineHeight,
                    fontWeight: FontWeight.bold,
                    color: repeated
                        ? Colors.white
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            SizedBox(height: m.countGap),
          ],
          Container(
            width: 1.5,
            height: max(0.0, m.teamBlockHeight - m.vsTextHeight - badgeHeight),
            color: theme.colorScheme.outlineVariant,
          ),
        ],
      ),
    );
  }
}

class TeamColumn extends StatelessWidget {
  final Team team;
  final CourtCardMetrics metrics;
  final Player? selectedPlayer;
  final Function(Player) onPlayerTap;
  final Function(Player) onPlayerLongPress;

  const TeamColumn({
    super.key,
    required this.team,
    required this.metrics,
    this.selectedPlayer,
    required this.onPlayerTap,
    required this.onPlayerLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final availableWidth = constraints.maxWidth;
      return Center(
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPlayerTag(team.player1, availableWidth),
              SizedBox(height: metrics.tagGap),
              _buildPlayerTag(team.player2, availableWidth),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildPlayerTag(Player player, double maxWidth) {
    final m = metrics;
    final markSize = max(14 * m.scale, m.nameSize * 0.35);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        PlayerTag(
          player: player,
          isSelected: selectedPlayer?.id == player.id,
          onTap: () => onPlayerTap(player),
          onLongPress: () => onPlayerLongPress(player),
          scale: m.scale,
          maxWidth: maxWidth,
          preferredFontSize: m.nameFontSize,
        ),
        if (player.isMustRest)
          Positioned(
            top: -markSize * 0.3,
            right: -markSize * 0.3,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 2)],
              ),
              child: Icon(Icons.coffee_outlined,
                  size: markSize, color: AppColors.oneRoundRest),
            ),
          ),
      ],
    );
  }
}

/// 札の背景に重ねる性別の色の濃さ。遠くからでも男女を見分けられるようにする。
const double _tagBackgroundAlpha = 0.18;

/// 札の枠線の太さ。枠線は性別の色で描く。
const double _tagBorderWidth = 2;

/// 長い名前を縮めるときの下限（元の大きさに対する割合）。
const double _minNameScale = 0.7;

/// 長い名前を縮めるときの下限（論理ピクセル）。
const double _minNameFontSize = 14;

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
        MatchHistoryLayoutTokens.standardNameFontSize * scale;
    final horizontalPadding = min(8 * scale, maxWidth / 2);
    final borderWidth = _tagBorderWidth * scale;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(8 * scale),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        constraints: BoxConstraints(
          minWidth: min(max(80 * scale, fontSize * 3), maxWidth),
          maxWidth: maxWidth,
          // 縮めた長い名前の札も、ほかの札と同じ高さにする。
          minHeight: max(
            MatchHistoryLayoutTokens.playerTagHeightBase * scale,
            MediaQuery.textScalerOf(context).scale(fontSize) * _nameLineHeight +
                borderWidth * 2,
          ),
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary
              : genderColor.withValues(alpha: _tagBackgroundAlpha),
          borderRadius: BorderRadius.circular(8 * scale),
          border: Border.all(
            color: isSelected ? AppColors.primary : genderColor,
            width: borderWidth,
          ),
        ),
        child: _FittedName(
          name: player.name,
          style: TextStyle(
            fontSize: fontSize,
            height: _nameLineHeight,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : AppColors.text,
          ),
          minFontSize: max(fontSize * _minNameScale, _minNameFontSize),
          availableWidth: maxWidth - (horizontalPadding + borderWidth) * 2,
        ),
      ),
    );
  }
}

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
    final maxShrink = max(1.0, style.fontSize! / minFontSize);
    // 元の大きさで描いた名前を、最大 maxShrink 分の1まで縮める。
    // その幅にも収まらない分は Text が省略記号で切る。
    // 札の幅を揃える処理が内在サイズを使うため、LayoutBuilder は使わない。
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: max(0.0, availableWidth) * maxShrink,
        ),
        child: text,
      ),
    );
  }
}
