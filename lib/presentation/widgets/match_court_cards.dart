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
    MatchType.mixedDoubles => Colors.orange.shade900,
    MatchType.fixedDoubles => Colors.teal.shade700,
  };
}

/// カードの見出しと VS の行の高さ（文字の大きさに対する倍率）。
const double _lineHeight = 1.2;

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

  /// 1列に並べるか（カード左右の余白をなくす）。
  final bool singleColumn;

  const CourtCardMetrics({
    required this.nameSize,
    required this.scale,
    required this.textScale,
    required this.singleColumn,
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
        nameSize * 1.5 + tagBorder * 2,
      );
  double get tagGap => max(4 * scale, nameSize * 0.15);
  double get teamHeight => tagHeight * 2 + tagGap;

  double get headerVerticalPadding => 4 * scale;

  /// 見出しの下線の太さ。
  static const double headerBorder = 1;
  double get headerHeight =>
      max(labelSize * _lineHeight, badgeHeight) +
      headerVerticalPadding * 2 +
      headerBorder;
  double get bodyPadding => 8 * scale;

  double get vsHorizontalPadding => 8 * scale;
  double get vsWidth => vsHorizontalPadding * 2 + labelSize * 1.4;
  double get vsTextHeight => labelSize * _lineHeight;

  /// カード1枚の高さ。
  double get cardHeight => headerHeight + bodyPadding * 2 + teamHeight;

  /// カードの幅から、1チームの列の幅を求める。
  double teamWidth(double cardWidth) =>
      (cardWidth - bodyPadding * 2 - vsWidth) / 2;
}

/// コートの並べ方（列数）と名前の大きさ。
class CourtLayout {
  /// この文字数の名前が、縮めずに札に収まる大きさまでにする。
  static const double typicalNameLength = 4;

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
          );
      bool fitsWidth(double size) {
        final m = metricsFor(size);
        final inner =
            m.teamWidth(cardWidth) - (m.tagHorizontalPadding + m.tagBorder) * 2;
        return inner >= size * typicalNameLength;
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
                Expanded(child: _buildTeam(game.teamA)),
                _VSDivider(metrics: m),
                Expanded(child: _buildTeam(game.teamB)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeam(Team team) => TeamColumn(
        team: team,
        metrics: metrics,
        selectedPlayer: selectedPlayer,
        onPlayerTap: onPlayerTap,
        onPlayerLongPress: onPlayerLongPress,
      );

  /// 2回目以上の組み合わせだけを「2回目」のように示す。
  /// 1回目（初めて）は表示しない。
  List<String> _repeatLabels() {
    if (!showPairInfo) return const [];
    final pairA = _pairCount(game.teamA);
    final pairB = _pairCount(game.teamB);
    return [
      if (pairA > 1) '左ペア$pairA回目',
      if (fourPlayerCount > 1) '同じ4人$fourPlayerCount回目',
      if (pairB > 1) '右ペア$pairB回目',
    ];
  }

  Widget _buildHeader() {
    final m = metrics;
    final repeats = _repeatLabels();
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
          Text(
            '第${index + 1}コート',
            maxLines: 1,
            style: TextStyle(
              color: AppColors.text,
              fontSize: m.labelFontSize,
              height: _lineHeight,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final label in repeats)
                      Padding(
                        padding: EdgeInsets.only(left: 6 * scale),
                        child: _HeaderBadge(
                          label: label,
                          color: Colors.orange.shade900,
                          metrics: m,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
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

class _VSDivider extends StatelessWidget {
  final CourtCardMetrics metrics;

  const _VSDivider({required this.metrics});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = metrics;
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
          Container(
            width: 1.5,
            height: max(0.0, m.teamHeight - m.vsTextHeight),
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
                  size: markSize, color: Colors.brown),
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
            MediaQuery.textScalerOf(context).scale(fontSize) * 1.5 +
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
            height: 1.5,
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
