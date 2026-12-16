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

/// 休憩欄の札の内側の余白。ボタンと並べる狭い欄では横を詰める。
EdgeInsets _restingChipPadding(BuildContext context, double fontSize) =>
    EdgeInsets.symmetric(
      horizontal: fontSize * (_DenseResting.of(context) ? 0.2 : 0.4),
      vertical: fontSize * (_DenseResting.of(context) ? 0.25 : 0.4),
    );

/// 休憩欄を詰めて表示する（試合画面の下の帯でボタンと並べるとき）。
class _DenseResting extends InheritedWidget {
  const _DenseResting({required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_DenseResting>() != null;

  @override
  bool updateShouldNotify(_DenseResting oldWidget) => false;
}

class RestingContainer extends StatelessWidget {
  final Session session;
  final PlayerStatsPool pool;
  final double scale;
  final double maxWidth;
  final String? selectedPlayerId;
  final Function(Player) onPlayerTap;
  final Function(Player) onPlayerLongPress;

  /// 折り返してよい行数。
  final int maxLines;

  /// 上の区切り線と余白を付けて、単独の帯として表示するか。
  /// 試合画面の下の帯にボタンと並べるときは付けない。
  final bool framed;

  const RestingContainer({
    super.key,
    required this.session,
    required this.pool,
    required this.scale,
    required this.maxWidth,
    this.selectedPlayerId,
    required this.onPlayerTap,
    required this.onPlayerLongPress,
    this.maxLines = 1,
    this.framed = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sortedResting = _sortedResting();
    final fontSize = _restingFontSize(context);
    final label = Text(
      framed
          ? '休憩 (${session.restingPlayers.length}名)'
          : '休憩 ${session.restingPlayers.length}名',
      style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: fontSize,
          color: AppColors.muted),
    );

    // 入りきらない人は「＋N名」にまとめ、押すと全員を一覧で表示する。
    final row = RestingOverflowRow(
      chipCount: sortedResting.length,
      spacing: framed ? 8 : 4,
      labelSpacing: framed ? 12 : 6,
      maxLines: maxLines,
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
    );
    if (!framed) return _DenseResting(child: row);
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
        child: row,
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
    final fontSize = _restingFontSize(context);
    return Semantics(
      button: true,
      label: '休憩中のほか$hiddenCount名を表示',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: _restingChipPadding(context, fontSize),
          // 札にはせず、押せる文字として見せる。
          child: Text(
            '＋$hiddenCount名',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: fontSize,
              color: AppColors.primary,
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

  /// 折り返してよい行数。入りきらない人は最後の行の「＋N名」にまとめる。
  final int maxLines;

  const RestingOverflowRow({
    super.key,
    required this.chipCount,
    required this.spacing,
    required this.labelSpacing,
    this.maxLines = 1,
    required super.children,
  }) : assert(children.length == 1 + chipCount * 2);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRestingOverflowRow(
        chipCount: chipCount,
        spacing: spacing,
        labelSpacing: labelSpacing,
        maxLines: maxLines,
      );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderRestingOverflowRow)
      ..chipCount = chipCount
      ..spacing = spacing
      ..labelSpacing = labelSpacing
      ..maxLines = maxLines;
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
    required int maxLines,
  })  : _chipCount = chipCount,
        _spacing = spacing,
        _labelSpacing = labelSpacing,
        _maxLines = maxLines;

  int _maxLines;
  set maxLines(int value) {
    if (value == _maxLines) return;
    _maxLines = value;
    markNeedsLayout();
  }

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

  /// [boxes] を左から詰めて、[_maxLines] 行に収まるなら各行の中身を返す。
  /// 先頭は見出しで、見出しの後ろだけ間隔を [_labelSpacing] にする。
  List<List<(RenderBox, double)>>? _pack(
      List<RenderBox> boxes, double maxWidth) {
    final lines = <List<(RenderBox, double)>>[[]];
    var x = 0.0;
    for (final (index, box) in boxes.indexed) {
      final gap = lines.last.isEmpty
          ? 0.0
          : index == 1
              ? _labelSpacing
              : _spacing;
      if (lines.last.isNotEmpty && x + gap + box.size.width > maxWidth) {
        if (lines.length == _maxLines) return null;
        lines.add([(box, 0)]);
        x = box.size.width;
      } else {
        lines.last.add((box, gap));
        x += gap + box.size.width;
      }
    }
    return lines;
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
    var lines = _pack([label, ...chips], constraints.maxWidth);
    for (var shown = _chipCount - 1; lines == null && shown >= 0; shown--) {
      lines = _pack([
        label,
        ...chips.take(shown),
        overflows[_chipCount - shown - 1],
      ], constraints.maxWidth);
    }
    lines ??= [
      [(label, 0)]
    ];

    var y = 0.0;
    for (final line in lines) {
      final lineHeight = line
          .map((c) => c.$1.size.height)
          .fold<double>(0, (a, b) => a > b ? a : b);
      var x = 0.0;
      for (final (child, gap) in line) {
        x += gap;
        _data(child)
          ..visible = true
          ..offset = Offset(x, y + (lineHeight - child.size.height) / 2);
        x += child.size.width;
      }
      y += lineHeight;
    }

    size = constraints.constrain(Size(constraints.maxWidth, y));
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
        padding: _restingChipPadding(context, fontSize),
        // 試合画面の札と同じく、名前の文字の色で男女を見せる。
        // 選んだ人は紺の枠で囲む（枠は常に描き、選んでいなければ透明）。
        decoration: BoxDecoration(
          border: Border.all(
            color: isSelected ? AppColors.primary : Colors.transparent,
            width: 2,
          ),
          borderRadius: BorderRadius.circular(AppRadius.sm),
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
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
