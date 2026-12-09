part of 'match_history_widgets.dart';

/// 休憩欄の文字の大きさ。タブレットでは少し離れても読めるよう大きくする。
/// 試合ボードのように離れて見る画面では [RestingFontScale] で大きくする。
double _restingFontSize(BuildContext context) =>
    (MediaQuery.sizeOf(context).shortestSide >= 600 ? 17 : 14) *
    RestingFontScale.of(context);

/// 休憩欄の文字の大きさの倍率を、下の休憩欄に伝える。
class RestingFontScale extends InheritedWidget {
  final double scale;

  const RestingFontScale({
    super.key,
    required this.scale,
    required super.child,
  });

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RestingFontScale>()?.scale ??
      1;

  @override
  bool updateShouldNotify(RestingFontScale oldWidget) =>
      scale != oldWidget.scale;
}

/// 休憩欄の札の内側の余白。
EdgeInsets _restingChipPadding(double fontSize) => EdgeInsets.symmetric(
      horizontal: fontSize * 0.85,
      vertical: fontSize * 0.4,
    );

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
    final sortedResting = _sortedResting();
    final fontSize = _restingFontSize(context);
    final label = Text(
      '休憩 (${session.restingPlayers.length}名)',
      style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: fontSize,
          color: AppColors.muted),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
              top: BorderSide(
                  color: theme.colorScheme.outlineVariant, width: 1.5))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        // 休憩欄は常に1行に保ち、コートの表示を縮めない。
        // 入りきらない人は「＋N名」にまとめ、押すと全員を一覧で表示する。
        child: RestingOverflowRow(
          chipCount: sortedResting.length,
          spacing: 8,
          labelSpacing: 12,
          children: [
            label,
            for (final p in sortedResting)
              _buildChip(p,
                  onTap: () => onPlayerTap(p),
                  onLongPress: () => onPlayerLongPress(p)),
            for (var hidden = 1; hidden <= sortedResting.length; hidden++)
              RestingOverflowChip(
                hiddenCount: hidden,
                onTap: () => _showAllResting(context, sortedResting),
              ),
          ],
        ),
      ),
    );
  }

  List<Player> _sortedResting() => List<Player>.from(session.restingPlayers)
    ..sort((a, b) => a.gender == b.gender
        ? a.name.compareTo(b.name)
        : (a.gender == Gender.male ? -1 : 1));

  Widget _buildChip(
    Player p, {
    required VoidCallback onTap,
    required VoidCallback onLongPress,
  }) {
    return RestingChip(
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
      onTap: onTap,
      onLongPress: onLongPress,
      scale: scale,
    );
  }

  Future<void> _showAllResting(
      BuildContext context, List<Player> players) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '休憩 (${players.length}名)',
                style: Theme.of(sheetContext)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in players)
                        _buildChip(
                          p,
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            onPlayerTap(p);
                          },
                          onLongPress: () {
                            Navigator.of(sheetContext).pop();
                            onPlayerLongPress(p);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 休憩欄の「＋N名」。入りきらなかった人数を示し、押すと全員を表示する。
class RestingOverflowChip extends StatelessWidget {
  final int hiddenCount;
  final VoidCallback onTap;

  const RestingOverflowChip({
    super.key,
    required this.hiddenCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fontSize = _restingFontSize(context);
    return Semantics(
      button: true,
      label: '休憩中のほか$hiddenCount名を表示',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: _restingChipPadding(fontSize),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppRadius.sheetTop),
            border: Border.all(color: theme.colorScheme.outline),
          ),
          child: Text(
            '＋$hiddenCount名',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: fontSize,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

/// 見出し・選手の札・「＋N名」を1行に並べる。
///
/// children は [見出し, 札 × chipCount, 「＋1名」…「＋chipCount名」] の順に渡す。
/// 札が全員入ればすべて表示し、入らなければ「＋N名」を置ける範囲で
/// 先頭から札を表示して、残りの人数に対応する「＋N名」を1つだけ表示する。
class RestingOverflowRow extends MultiChildRenderObjectWidget {
  final int chipCount;
  final double spacing;
  final double labelSpacing;

  const RestingOverflowRow({
    super.key,
    required this.chipCount,
    required this.spacing,
    required this.labelSpacing,
    required super.children,
  }) : assert(children.length == 1 + chipCount * 2);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRestingOverflowRow(
        chipCount: chipCount,
        spacing: spacing,
        labelSpacing: labelSpacing,
      );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderRestingOverflowRow)
      ..chipCount = chipCount
      ..spacing = spacing
      ..labelSpacing = labelSpacing;
  }
}

class _RestingOverflowParentData extends ContainerBoxParentData<RenderBox> {
  bool visible = false;
}

class _RenderRestingOverflowRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _RestingOverflowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _RestingOverflowParentData> {
  _RenderRestingOverflowRow({
    required int chipCount,
    required double spacing,
    required double labelSpacing,
  })  : _chipCount = chipCount,
        _spacing = spacing,
        _labelSpacing = labelSpacing;

  int _chipCount;
  set chipCount(int value) {
    if (value == _chipCount) return;
    _chipCount = value;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  double _labelSpacing;
  set labelSpacing(double value) {
    if (value == _labelSpacing) return;
    _labelSpacing = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _RestingOverflowParentData) {
      child.parentData = _RestingOverflowParentData();
    }
  }

  _RestingOverflowParentData _data(RenderBox child) =>
      child.parentData! as _RestingOverflowParentData;

  /// 表示する札の数を決める。全員入るなら chipCount を返す。
  int _visibleChipCount(double maxWidth, double labelWidth,
      List<double> chipWidths, List<double> overflowWidths) {
    var used = labelWidth;
    for (final w in chipWidths) {
      used += (used == labelWidth ? _labelSpacing : _spacing) + w;
    }
    if (used <= maxWidth) return _chipCount;

    for (var shown = _chipCount - 1; shown > 0; shown--) {
      var width = labelWidth + _labelSpacing;
      for (var i = 0; i < shown; i++) {
        width += chipWidths[i] + _spacing;
      }
      width += overflowWidths[_chipCount - shown - 1];
      if (width <= maxWidth) return shown;
    }
    return 0;
  }

  @override
  void performLayout() {
    final children = getChildrenAsList();
    final childConstraints = BoxConstraints(maxWidth: constraints.maxWidth);
    for (final child in children) {
      child.layout(childConstraints, parentUsesSize: true);
      _data(child).visible = false;
    }
    if (children.isEmpty) {
      size = constraints.smallest;
      return;
    }

    final label = children.first;
    final chips = children.sublist(1, 1 + _chipCount);
    final overflows = children.sublist(1 + _chipCount);
    final shown = _visibleChipCount(
      constraints.maxWidth,
      label.size.width,
      [for (final c in chips) c.size.width],
      [for (final c in overflows) c.size.width],
    );

    final visible = <RenderBox>[
      label,
      ...chips.take(shown),
      if (shown < _chipCount) overflows[_chipCount - shown - 1],
    ];
    final rowHeight = visible
        .map((c) => c.size.height)
        .fold<double>(0, (a, b) => a > b ? a : b);

    var x = 0.0;
    for (final (index, child) in visible.indexed) {
      if (index == 1) {
        x += _labelSpacing;
      } else if (index > 1) {
        x += _spacing;
      }
      _data(child)
        ..visible = true
        ..offset = Offset(x, (rowHeight - child.size.height) / 2);
      x += child.size.width;
    }

    size = constraints.constrain(Size(constraints.maxWidth, rowHeight));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    var child = firstChild;
    while (child != null) {
      final data = _data(child);
      if (data.visible) context.paintChild(child, offset + data.offset);
      child = data.nextSibling;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    var child = lastChild;
    while (child != null) {
      final data = _data(child);
      if (data.visible) {
        final hit = result.addWithPaintOffset(
          offset: data.offset,
          position: position,
          hitTest: (result, transformed) =>
              child!.hitTest(result, position: transformed),
        );
        if (hit) return true;
      }
      child = data.previousSibling;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    var child = firstChild;
    while (child != null) {
      final data = _data(child);
      if (data.visible) visitor(child);
      child = data.nextSibling;
    }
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
    final fontSize = _restingFontSize(context);
    final iconSize = fontSize * 1.05;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: _restingChipPadding(fontSize),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primaryContainer
              : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.sheetTop),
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
                    size: iconSize, color: theme.colorScheme.error),
              ),
              const SizedBox(width: 4),
            ] else ...[
              if (player.isMustRest) ...[
                Icon(Icons.coffee_outlined,
                    size: iconSize, color: AppColors.oneRoundRest),
                const SizedBox(width: 4),
              ],
              if (isRestingByConstraint) ...[
                Icon(Icons.child_care,
                    size: iconSize, color: AppColors.childcare),
                const SizedBox(width: 4),
              ],
              if (consecutiveRests >= 2) ...[
                Icon(Icons.bedtime, size: iconSize, color: color),
                const SizedBox(width: 4),
                Text(
                  '$consecutiveRests',
                  style: TextStyle(
                    fontFamily: AppFonts.of(context).number,
                    fontSize: fontSize * 0.9,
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
                fontFamily: AppFonts.of(context).name,
                fontWeight: FontWeight.bold,
                fontSize: fontSize,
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
