part of 'match_history_widgets.dart';

class MatchHistoryLayoutTokens {
  const MatchHistoryLayoutTokens._();

  static const double standardNameFontSize = 20;
  static const double playerTagHeightBase = 20.0;
  static const double gameCardSpacing = 12.0;

  /// 広さに余裕があるときのコートどうしの間。
  static const double roomyCardSpacing = 20.0;

  /// 高さが余るときに、コートどうしの間へさらに足す幅の上限。
  static const double maxExtraCardGap = 16.0;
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

/// 名前の行の高さ（文字の大きさに対する倍率）。
const double _nameLineHeight = 1.25;

/// コート番号の行の高さ（文字の大きさに対する倍率）。
const double _courtNumberLineHeight = 1.1;

/// ペアを組んだ回数を出す場所。
enum PairInfoPlacement {
  /// 出さない。
  none,

  /// ペアの名前の下（横向きの画面）。1回目も出す。
  below,

  /// ペアの囲みの右上（縦向きの画面）。高さを使わないよう、2回目以上のときだけ出す。
  corner,
}

/// 名前の文字の大きさ（画面上の大きさ）から、コートカードの各部の寸法を決める。
///
/// 試合画面は体育館で離れて見るため、使える広さの中で名前がいちばん大きく
/// なる並べ方と文字の大きさを [CourtLayout.compute] で選ぶ。
///
/// カードは、見出し（コート番号・試合形式）の下に、左右のペアの囲みと、
/// その間のネット（縦の線と VS）を並べる。名前の左には性別の色の線を置く。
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

  /// 広さに余裕があり、カードの内側の余白を広く取るか。
  final bool spacious;

  const CourtCardMetrics({
    required this.nameSize,
    required this.scale,
    required this.textScale,
    required this.singleColumn,
    this.pairInfo = PairInfoPlacement.below,
    this.spacious = false,
  });

  /// [Text] に渡す名前の fontSize。
  double get nameFontSize => nameSize / textScale;

  /// 「コート」・VS・試合形式などの文字の画面上の大きさ。
  double get labelSize => max(11 * scale, nameSize * 0.4);
  double get labelFontSize => labelSize / textScale;

  /// コート番号の数字の画面上の大きさ。
  double get courtNumberSize => labelSize * 1.35;
  double get courtNumberFontSize => courtNumberSize / textScale;

  /// 試合形式の札の文字の画面上の大きさ。
  double get badgeSize => max(10 * scale, labelSize * 0.8);
  double get badgeFontSize => badgeSize / textScale;
  double get badgeVerticalPadding => labelSize * 0.12;
  double get badgeHeight => badgeSize * _lineHeight + badgeVerticalPadding * 2;

  /// 名前の左に置く、性別の色の線の太さと、名前との間。
  static double genderBarWidthFor(double nameSize, double scale) =>
      max(5 * scale, nameSize * 0.16);
  static double genderBarGapFor(double nameSize, double scale) =>
      max(6 * scale, nameSize * 0.22);
  double get genderBarWidth => genderBarWidthFor(nameSize, scale);
  double get genderBarGap => genderBarGapFor(nameSize, scale);

  /// 名前の札の左右の余白（選んだときの塗りの余白）。
  static double tagPaddingFor(double scale) => 6 * scale;
  double get tagHorizontalPadding => tagPaddingFor(scale);
  double get tagHeight => max(
        MatchHistoryLayoutTokens.playerTagHeightBase * scale,
        nameSize * _nameLineHeight,
      );
  double get tagGap => max(5 * scale, nameSize * 0.16);
  double get teamHeight => tagHeight * 2 + tagGap;

  /// 名前の文字が使える幅（札の余白と性別の色の線を除く）。
  double nameWidth(double cardWidth) =>
      teamWidth(cardWidth) -
      panelHorizontalPadding * 2 -
      tagHorizontalPadding * 2 -
      genderBarWidth -
      genderBarGap -
      cornerCountWidth;

  /// 右上に出すペアの回数のために、名前の横に空けておく幅。
  double get cornerCountWidth =>
      pairInfo == PairInfoPlacement.corner ? countSize * 3.2 : 0;

  /// 回数の表示（ペアの回数・同じ4人の回数）の文字の画面上の大きさ。
  double get countSize => max(10.5 * scale, labelSize * 0.75);
  double get countFontSize => countSize / textScale;
  double get countHeight => countSize * _lineHeight;
  double get countGap => tagGap * 0.5;

  /// ペアの囲みの内側の余白。
  double get panelHorizontalPadding => max(6 * scale, nameSize * 0.15);
  double get panelVerticalPadding => max(3 * scale, nameSize * 0.15);

  /// ペアの囲み（名前2人分と、その下のペアの回数）の高さ。
  double get teamBlockHeight =>
      panelVerticalPadding * 2 +
      teamHeight +
      (pairInfo == PairInfoPlacement.below ? countGap + countHeight : 0);

  double get headerVerticalPadding => 3 * scale;
  double get headerHeight =>
      max(courtNumberSize * _courtNumberLineHeight, badgeHeight) +
      headerVerticalPadding * 2;

  /// カードの内側の余白。コートどうしの間（[MatchHistoryLayoutTokens]）より
  /// 狭くして、コートのまとまりが分かるようにする。
  double get bodyPadding => (spacious ? 10 : 6) * scale;

  /// ネット（ペアの囲みの間）の幅と線の太さ。
  double get vsWidth => max(labelSize * 1.8, 24 * scale);
  double get netLineWidth => max(3 * scale, nameSize * 0.05);

  /// カード1枚の高さ。
  double get cardHeight => headerHeight + bodyPadding + teamBlockHeight;

  /// カードの幅から、1チームの囲みの幅を求める。
  double teamWidth(double cardWidth) =>
      (cardWidth - bodyPadding * 2 - vsWidth) / 2;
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

  /// 高さに収まらず、縦にスクロールして見せるか。
  final bool scrolls;

  const CourtLayout({
    required this.columns,
    required this.cardWidth,
    required this.metrics,
    this.scrolls = false,
  });

  static CourtLayout compute({
    required int count,
    required double width,
    required double height,
    required double scale,
    required double textScale,
    required double spacing,
    PairInfoPlacement pairInfo = PairInfoPlacement.below,
    double nameLength = typicalNameLength,
    bool spacious = false,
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
          spacious: spacious,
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
            spacious: spacious,
          );
      bool fitsWidth(double size) {
        return metricsFor(size).nameWidth(cardWidth) >= size * nameLength;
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
          spacious: spacious,
        ),
        scrolls: true,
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
    final textScale = MediaQuery.textScalerOf(context).scale(100) / 100;
    final nameLength = CourtLayout.nameLengthFor(session.games.expand((g) => [
          g.teamA.player1.name,
          g.teamA.player2.name,
          g.teamB.player1.name,
          g.teamB.player2.name,
        ]));
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;

    CourtLayout layoutFor(
      PairInfoPlacement pairInfo, {
      required bool spacious,
    }) =>
        CourtLayout.compute(
          count: session.games.length,
          width: screenWidth,
          height: availableHeight,
          scale: scale,
          textScale: textScale,
          spacing: _spacingFor(spacious),
          pairInfo: pairInfo,
          nameLength: nameLength,
          spacious: spacious,
        );

    CourtLayout chooseLayout({required bool spacious}) {
      if (!showPairInfo) {
        return layoutFor(PairInfoPlacement.none, spacious: spacious);
      }
      if (!portrait) {
        return layoutFor(PairInfoPlacement.below, spacious: spacious);
      }
      // 縦向きは幅が足りなくなりやすいので、ふだんは回数を囲みの右上に出す。
      // 高さに余裕があり、名前の下に出したほうが名前を大きくできるときは下に出す。
      final corner = layoutFor(PairInfoPlacement.corner, spacious: spacious);
      final below = layoutFor(PairInfoPlacement.below, spacious: spacious);
      final belowIsBetter = corner.scrolls
          ? !below.scrolls
          : !below.scrolls &&
              below.metrics.nameSize > corner.metrics.nameSize * 1.05;
      return belowIsBetter ? below : corner;
    }

    // コートの間とカードの内側の余白は、名前をほとんど小さくせずに済むときだけ広げる。
    final compact = chooseLayout(spacious: false);
    final roomy = chooseLayout(spacious: true);
    final useRoomy = !roomy.scrolls &&
        roomy.metrics.nameSize >= compact.metrics.nameSize * 0.95;
    final layout = useRoomy ? roomy : compact;
    final spacing = _spacingFor(useRoomy);

    // 高さが余るときは、コートの間を少し広げ、残りを上下に分けて中央に置く。
    var runSpacing = spacing;
    var topPadding = 0.0;
    final rows = (session.games.length / layout.columns).ceil();
    if (!layout.scrolls &&
        rows > 0 &&
        availableHeight > 0 &&
        availableHeight.isFinite) {
      final used = rows * layout.metrics.cardHeight + (rows - 1) * runSpacing;
      final extra = availableHeight - used;
      if (extra > 0) {
        final extraGap = rows > 1
            ? min(extra / (rows + 1),
                MatchHistoryLayoutTokens.maxExtraCardGap * scale)
            : 0.0;
        runSpacing += extraGap;
        topPadding = (extra - extraGap * (rows - 1)) / 2;
      }
    }

    return Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: Wrap(
        spacing: spacing,
        runSpacing: runSpacing,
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
      ),
    );
  }

  /// コートどうしの間。
  double _spacingFor(bool spacious) =>
      (spacious
          ? MatchHistoryLayoutTokens.roomyCardSpacing
          : MatchHistoryLayoutTokens.gameCardSpacing) *
      scale;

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

const String _pairCountTooltip = 'このペアで組んだ回数（この試合を含む）';
const String _groupCountTooltip = '同じ4人で試合をした回数（この試合を含む）';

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
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14 * scale),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14142440),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeader(context),
          Padding(
            padding: EdgeInsets.fromLTRB(
                m.bodyPadding, 0, m.bodyPadding, m.bodyPadding),
            child: Row(
              children: [
                Expanded(child: _buildTeam(game.teamA)),
                _Net(metrics: m),
                Expanded(child: _buildTeam(game.teamB)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeam(Team team) {
    final m = metrics;
    final count = _pairCount(team);
    // 高さは中身で決まり、計算上は [CourtCardMetrics.teamBlockHeight] になる。
    // 高さを固定すると、端数のずれで中身があふれることがある。
    final panel = Container(
      padding: EdgeInsets.symmetric(
        horizontal: m.panelHorizontalPadding,
        vertical: m.panelVerticalPadding,
      ),
      // ペアを細い線でうっすら囲み、2人で1組だと分かるようにする。
      // 線は上に重ねて描き、名前の幅は変えない。
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: AppColors.outline, width: max(1, scale)),
        borderRadius: BorderRadius.circular(10 * scale),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 右上に回数を出すときは、名前がその下に潜らないよう幅を空けておく。
          Padding(
            padding: EdgeInsets.only(right: m.cornerCountWidth),
            child: TeamColumn(
              team: team,
              metrics: m,
              selectedPlayer: selectedPlayer,
              onPlayerTap: onPlayerTap,
              onPlayerLongPress: onPlayerLongPress,
            ),
          ),
          if (m.pairInfo == PairInfoPlacement.below) ...[
            SizedBox(height: m.countGap),
            SizedBox(
              height: m.countHeight,
              child: count > 0
                  ? Padding(
                      padding: EdgeInsets.only(
                        left: m.tagHorizontalPadding +
                            m.genderBarWidth +
                            m.genderBarGap,
                      ),
                      child: _CountText(
                        tooltip: _pairCountTooltip,
                        label: 'ペア',
                        count: count,
                        metrics: m,
                      ),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
    if (m.pairInfo != PairInfoPlacement.corner || count < 2) return panel;
    return Stack(
      // 囲みは右上の表示があってもチームの幅いっぱいに広げる。
      fit: StackFit.passthrough,
      children: [
        panel,
        Positioned(
          top: m.panelVerticalPadding * 0.5,
          right: m.panelHorizontalPadding * 0.6,
          child: _CountText(
            tooltip: _pairCountTooltip,
            label: '',
            count: count,
            metrics: m,
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final m = metrics;
    final fonts = AppFonts.of(context);
    final typeColor = _getMatchTypeColor(game.type);
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.bodyPadding + 4 * scale,
        vertical: m.headerVerticalPadding,
      ),
      child: SizedBox(
        height: m.headerHeight - m.headerVerticalPadding * 2,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Semantics(
              label: '第${index + 1}コート',
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '${index + 1}',
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: fonts.number,
                        color: AppColors.primary,
                        fontSize: m.courtNumberFontSize,
                        height: _courtNumberLineHeight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: m.labelSize * 0.25),
                    Text(
                      'コート',
                      maxLines: 1,
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: m.labelFontSize * 0.8,
                        height: _lineHeight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: m.labelSize * 0.6),
            Tooltip(
              message: game.type.japaneseName,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: m.badgeSize * 0.6,
                  vertical: m.badgeVerticalPadding,
                ),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(m.badgeSize),
                ),
                child: Text(
                  game.type.displayName,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: fonts.number,
                    fontSize: m.badgeFontSize,
                    height: _lineHeight,
                    fontWeight: FontWeight.w700,
                    letterSpacing: m.badgeSize * 0.06,
                    color: typeColor,
                  ),
                ),
              ),
            ),
            // 同じ4人の試合は、2回目以上のときだけ右端に知らせる。
            Expanded(
              child: fourPlayerCount > 1
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: _CountText(
                        tooltip: _groupCountTooltip,
                        label: '同じ4人',
                        count: fourPlayerCount,
                        metrics: m,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

/// 「ペア 2回目」のような回数の表示。2回目以上はオレンジで目立たせる。
class _CountText extends StatelessWidget {
  final String tooltip;
  final String label;
  final int count;
  final CourtCardMetrics metrics;

  const _CountText({
    required this.tooltip,
    required this.label,
    required this.count,
    required this.metrics,
  });

  @override
  Widget build(BuildContext context) {
    final repeated = count > 1;
    return Tooltip(
      message: tooltip,
      child: Text(
        label.isEmpty ? '$count回目' : '$label $count回目',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: metrics.countFontSize,
          height: _lineHeight,
          fontWeight: repeated ? FontWeight.w700 : FontWeight.w500,
          color: repeated ? AppColors.repeat : AppColors.muted,
        ),
      ),
    );
  }
}

/// 左右のペアの間のネット。縦の線の真ん中に VS を置く。
class _Net extends StatelessWidget {
  final CourtCardMetrics metrics;

  const _Net({required this.metrics});

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    return SizedBox(
      width: m.vsWidth,
      height: m.teamBlockHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: m.netLineWidth,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(m.netLineWidth),
            ),
          ),
          Container(
            color: AppColors.card,
            padding: EdgeInsets.symmetric(vertical: m.labelSize * 0.25),
            child: Text(
              'VS',
              maxLines: 1,
              style: TextStyle(
                fontFamily: AppFonts.of(context).number,
                fontSize: m.labelFontSize * 0.8,
                height: _lineHeight,
                fontWeight: FontWeight.w700,
                letterSpacing: m.labelSize * 0.05,
                color: AppColors.primary,
              ),
            ),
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
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPlayerTag(team.player1, availableWidth),
          SizedBox(height: metrics.tagGap),
          _buildPlayerTag(team.player2, availableWidth),
        ],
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

/// 長い名前を縮めるときの下限（元の大きさに対する割合）。
///
/// 札の幅は4文字の名前が収まるように決める。「鈴木 健太」のように間に
/// 空白がある4文字までは少しだけ縮めて収め、5文字以上は縮めずに省略する。
const double _minNameScale = 0.85;

/// 長い名前を縮めるときの下限（論理ピクセル）。
const double _minNameFontSize = 14;

/// コート上の選手名。左に性別の色の線を置く。選んだ選手は紺で塗る。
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
    final screenSize = MediaQuery.textScalerOf(context).scale(fontSize);
    final barWidth = CourtCardMetrics.genderBarWidthFor(screenSize, scale);
    final barGap = CourtCardMetrics.genderBarGapFor(screenSize, scale);
    final horizontalPadding =
        min(CourtCardMetrics.tagPaddingFor(scale), maxWidth / 2);
    final radius = BorderRadius.circular(8 * scale);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: radius,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          minHeight: max(
            MatchHistoryLayoutTokens.playerTagHeightBase * scale,
            screenSize * _nameLineHeight,
          ),
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary
              : genderColor.withValues(alpha: 0.08),
          borderRadius: radius,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              key: const ValueKey('gender-bar'),
              width: barWidth,
              height: screenSize * 0.85,
              decoration: BoxDecoration(
                color: isSelected ? Colors.white : genderColor,
                borderRadius: BorderRadius.circular(barWidth),
              ),
            ),
            SizedBox(width: barGap),
            Flexible(
              child: _FittedName(
                name: player.name,
                style: TextStyle(
                  fontFamily: AppFonts.of(context).name,
                  fontSize: fontSize,
                  height: _nameLineHeight,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppColors.text,
                ),
                minFontSize: max(fontSize * _minNameScale, _minNameFontSize),
                availableWidth:
                    maxWidth - horizontalPadding * 2 - barWidth - barGap,
              ),
            ),
          ],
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
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: max(0.0, availableWidth) * maxShrink,
        ),
        child: text,
      ),
    );
  }
}
