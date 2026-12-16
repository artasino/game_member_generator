import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/game.dart';
import '../../domain/entities/match_type.dart';
import '../../domain/entities/player.dart';
import '../../domain/entities/session.dart';
import '../../domain/services/combination_history.dart';
import '../../domain/services/match_alternative.dart';
import '../../domain/services/match_generation_planner.dart'
    show ApprovedRestUnavailable;
import '../di/app_scope.dart';
import '../notifiers/player_notifier.dart';
import '../notifiers/session_notifier.dart';
import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/match_alternatives_dialog.dart';
import 'combination_history_screen.dart';
import 'match_board_screen.dart';
import '../widgets/match_history_widgets.dart';

const _kSessionAnimationDuration = Duration(milliseconds: 180);
const _kSessionAnimationCurve = Curves.easeOutCubic;

extension LayoutScale on BoxConstraints {
  /// 画面サイズに基づいた動的なスケール値を計算
  double calculateMatchScale(int gameCount) {
    // 基準幅 900.0 をベースに、1.0〜1.8 の範囲でスケーリング
    double scale = (maxWidth / 900.0).clamp(1.0, 1.8);

    // 5面以上では従来のコンパクトな表示を使う。
    if (gameCount > 4) {
      scale *= 0.85;
    }
    return scale;
  }
}

class MatchHistoryScreen extends StatefulWidget {
  /// メンバーのタブを開く。試合を作るのに人数が足りないときに使う。
  final VoidCallback? onOpenMembers;

  const MatchHistoryScreen({super.key, this.onOpenMembers});

  @override
  State<MatchHistoryScreen> createState() => _MatchHistoryScreenState();
}

class _MatchHistoryScreenState extends State<MatchHistoryScreen> {
  static const _coachMarkKey = 'coach_mark_swap_mode_v1_shown';
  static const _kPostGenerateCooldown = Duration(milliseconds: 900);

  int? _currentIndex;
  Player? _selectedPlayer;
  bool _coachMarkCheckStarted = false;
  bool _isVisible = false;
  bool _isActionCoolingDown = false;
  Timer? _cooldownTimer;

  late final SessionNotifier _sessionNotifier;
  late final PlayerNotifier _playerNotifier;
  bool _providersBound = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // タブ切り替えで裏に回っている間は false になる。
    _isVisible = Visibility.of(context);
    if (!_providersBound) {
      _sessionNotifier = AppScope.of(context).sessionNotifier;
      _playerNotifier = AppScope.of(context).playerNotifier;
      _sessionNotifier.addListener(_maybeShowCoachMark);
      _providersBound = true;
    }
    _maybeShowCoachMark();
  }

  /// 入れ替え操作の案内は、試合画面を開いていて試合が1つ以上あるときに出す。
  /// 起動直後は試合画面が裏で読み込まれるため、表示中かどうかも確認する。
  void _maybeShowCoachMark() {
    if (_coachMarkCheckStarted ||
        !_isVisible ||
        _sessionNotifier.sessions.isEmpty) {
      return;
    }
    _coachMarkCheckStarted = true;
    _showCoachMarkIfNeeded();
  }

  Future<void> _showCoachMarkIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    final hasShown = prefs.getBool(_coachMarkKey) ?? false;
    if (hasShown || !mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('はじめての操作ガイド',
              style: TextStyle(fontWeight: FontWeight.w900)),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('・右上の「⋯ → 選手を入れ替える」からも開始できます。'),
              SizedBox(height: 8),
              Text('・選手を長押しすると、その選手を起点にすぐ入れ替えできます。'),
              SizedBox(height: 8),
              Text('・入れ替え中は、交換したい相手をタップしてください。'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      await prefs.setBool(_coachMarkKey, true);
    });
  }

  @override
  void dispose() {
    if (_providersBound) {
      _sessionNotifier.removeListener(_maybeShowCoachMark);
    }
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _updateIndexSafely({int? targetIndex}) {
    if (!mounted) return;
    setState(() {
      final count = _sessionNotifier.sessions.length;
      if (count == 0) {
        _currentIndex = null;
      } else {
        _currentIndex = (targetIndex ?? count - 1).clamp(0, count - 1);
      }
      _selectedPlayer = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: _sessionNotifier,
      builder: (context, _) {
        final sessions = _sessionNotifier.sessions;

        if (sessions.isEmpty) {
          _currentIndex = null;
        } else if (_currentIndex == null || _currentIndex! >= sessions.length) {
          _currentIndex = sessions.length - 1;
        }

        final session = sessions.isNotEmpty ? sessions[_currentIndex!] : null;
        final bool isSwapping = _selectedPlayer != null;

        return Scaffold(
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 2,
            automaticallyImplyLeading: false,
            centerTitle: true,
            toolbarHeight: 56,
            // 入れ替え中は、色を足さずに帯を濃くして、文字で知らせる。
            backgroundColor: isSwapping ? AppColors.text : null,
            leading: isSwapping
                ? null
                : IconButton(
                    icon: const Icon(Icons.undo_rounded),
                    onPressed: _sessionNotifier.canUndo
                        ? () => _showUndoLastConfirm(context)
                        : null,
                    tooltip: '元に戻す',
                  ),
            title: MatchHistoryHeader(
              session: session,
              total: sessions.length,
              currentIndex: _currentIndex,
              selectedPlayer: _selectedPlayer,
              onIndexChange: (idx) => _updateIndexSafely(targetIndex: idx),
              onCancelSwap: () => setState(() => _selectedPlayer = null),
            ),
            actions: isSwapping
                ? null
                : [
                    if (session != null)
                      IconButton(
                        tooltip: '全画面で表示',
                        icon: const Icon(Icons.fullscreen),
                        onPressed: () =>
                            MatchBoardScreen.open(context, session.index),
                      ),
                    _buildPopupMenu(session),
                  ],
          ),
          body: Column(
            children: [
              _buildGenerationStatusBanner(colorScheme),
              Expanded(
                child: AnimatedSwitcher(
                  duration: _kSessionAnimationDuration,
                  reverseDuration: _kSessionAnimationDuration,
                  switchInCurve: _kSessionAnimationCurve,
                  switchOutCurve: _kSessionAnimationCurve,
                  transitionBuilder: (child, animation) {
                    final offsetAnimation = Tween<Offset>(
                      begin: const Offset(0.0, 0.025),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: offsetAnimation,
                        child: child,
                      ),
                    );
                  },
                  child: session == null
                      ? KeyedSubtree(
                          key: const ValueKey('empty-history'),
                          child: _buildEmpty(colorScheme),
                        )
                      : KeyedSubtree(
                          key: ValueKey('session-${session.index}'),
                          child: _buildContent(session),
                        ),
                ),
              ),
            ],
          ),
          bottomNavigationBar:
              session == null ? null : _buildRoundActions(session, colorScheme),
        );
      },
    );
  }

  Widget _buildGenerationStatusBanner(ColorScheme colorScheme) {
    final isGenerating = _sessionNotifier.isGenerating;
    if (!isGenerating && !_isActionCoolingDown) {
      return const SizedBox.shrink();
    }

    final statusMessage =
        isGenerating ? '組み合わせを計算中…' : '完了しました。次の操作まで少しお待ちください…';

    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LinearProgressIndicator(
            minHeight: 3,
            value: isGenerating ? null : 1,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Icon(
                  isGenerating
                      ? Icons.autorenew_rounded
                      : Icons.hourglass_top_rounded,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    statusMessage,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPopupMenu(Session? session) {
    return PopupMenuButton<String>(
        tooltip: '試合メニュー',
        onSelected: (value) async {
          if (value == 'swap_players' && session != null) {
            await _showSwapSourceSelector(session);
          } else if (value == 'copy_session' && session != null) {
            await _copySession(session);
          } else if (value == 'combination_rankings') {
            await Navigator.of(context).push<void>(MaterialPageRoute(
              builder: (_) => CombinationHistoryScreen(
                history: CombinationHistory(
                  _sessionNotifier.sessions,
                  _playerNotifier.players,
                ),
              ),
            ));
          } else if (value == 'clear_history') {
            await _showClearConfirm(context);
          } else if (value == 'delete_session') {
            final session = _currentSessionOrNull();
            if (session != null) {
              await _deleteSessionWithUndo(session.index);
            }
          }
        },
        itemBuilder: (context) => [
              if (session != null)
                const PopupMenuItem(
                  value: 'swap_players',
                  child: ListTile(
                    leading: Icon(Icons.swap_horiz),
                    title: Text('選手を入れ替える'),
                  ),
                ),
              if (session != null)
                const PopupMenuItem(
                  value: 'copy_session',
                  child: ListTile(
                    leading: Icon(Icons.copy),
                    title: Text('組み合わせをコピー'),
                  ),
                ),
              const PopupMenuItem(
                value: 'combination_rankings',
                child: ListTile(
                  leading: Icon(Icons.leaderboard_outlined),
                  title: Text('組み合わせランキング'),
                ),
              ),
              const PopupMenuItem(
                value: 'delete_session',
                child: ListTile(
                  leading: Icon(Icons.delete_forever_outlined),
                  title: Text('この試合を削除'),
                ),
              ),
              const PopupMenuItem(
                value: 'clear_history',
                child: ListTile(
                  leading: Icon(Icons.delete_outline_rounded),
                  title: Text('全履歴を削除'),
                ),
              ),
            ]);
  }

  Future<void> _copySession(Session session) async {
    final text = StringBuffer('第${session.index}試合');
    for (final (index, game) in session.games.indexed) {
      text.writeln();
      text.write(
        '${index + 1}番コート（${game.type.displayName}） '
        '${game.teamA.player1.name}・${game.teamA.player2.name} vs '
        '${game.teamB.player1.name}・${game.teamB.player2.name}',
      );
    }
    final resting =
        session.restingPlayers.map((player) => player.name).join('、');
    text.write('\n休憩 ${resting.isEmpty ? 'なし' : resting}');

    String feedback;
    try {
      await Clipboard.setData(ClipboardData(text: text.toString()));
      feedback = '組み合わせをコピーしました';
    } on PlatformException {
      feedback = '組み合わせをコピーできませんでした';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(feedback)),
    );
  }

  /// 試合がまだ無いとき。試合を作れる人数がいるかどうかで、次にすることを示す。
  Widget _buildEmpty(ColorScheme colorScheme) => AnimatedBuilder(
        animation: _playerNotifier,
        builder: (context, _) {
          const needed = 4;
          final active =
              _playerNotifier.players.where((p) => p.isActive).length;
          final enough = active >= needed;
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    enough ? '今日の参加は$active人です' : '試合には参加メンバーが$needed人以上必要です',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700),
                  ),
                  if (!enough) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '今は$active人です',
                      style:
                          const TextStyle(color: AppColors.text, fontSize: 15),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  if (enough)
                    FilledButton(
                      onPressed:
                          _sessionNotifier.isGenerating || _isActionCoolingDown
                              ? null
                              : () => _showSettings(false),
                      child: const Text('最初の試合を作成'),
                    )
                  else if (widget.onOpenMembers != null)
                    FilledButton(
                      onPressed: widget.onOpenMembers,
                      child: const Text('参加メンバーを選ぶ'),
                    ),
                ],
              ),
            ),
          );
        },
      );

  Session? _currentSessionOrNull() {
    final sessions = _sessionNotifier.sessions;
    if (_currentIndex == null ||
        _currentIndex! < 0 ||
        _currentIndex! >= sessions.length) {
      return null;
    }
    return sessions[_currentIndex!];
  }

  Widget _buildContent(Session session) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = constraints.calculateMatchScale(session.games.length);
          final scopedPool =
              _sessionNotifier.getPlayerStatsPoolUpToSession(session.index);

          return Column(
            children: [
              Expanded(
                child: LayoutBuilder(builder: (context, viewport) {
                  const padding = EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    8,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  );
                  return SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: padding,
                    child: GamesArea(
                      session: session,
                      allSessions: _sessionNotifier.sessions,
                      pool: scopedPool,
                      scale: scale,
                      screenWidth:
                          max(0.0, viewport.maxWidth - padding.horizontal),
                      availableHeight:
                          max(0.0, viewport.maxHeight - padding.vertical),
                      selectedPlayer: _selectedPlayer,
                      onPlayerTap: (p) => _handleTap(session, p),
                      onPlayerLongPress: (p) =>
                          setState(() => _selectedPlayer = p),
                      showPairInfo: appSettings.value.showPairCount,
                    ),
                  );
                }),
              ),
            ],
          );
        },
      );

  Future<void> _showSwapSourceSelector(Session session) async {
    final players = <Player>[
      ...session.games.expand((game) => [
            game.teamA.player1,
            game.teamA.player2,
            game.teamB.player1,
            game.teamB.player2,
          ]),
      ...session.restingPlayers,
    ];
    final uniquePlayers = <String, Player>{for (final p in players) p.id: p}
        .values
        .toList()
      ..sort((a, b) => a.yomigana.compareTo(b.yomigana));
    if (uniquePlayers.isEmpty || !mounted) return;

    final selected = await showModalBottomSheet<Player>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: uniquePlayers.length,
            itemBuilder: (context, index) {
              final player = uniquePlayers[index];
              return ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(player.name),
                subtitle: Text(player.yomigana),
                onTap: () => Navigator.pop(sheetContext, player),
              );
            },
          ),
        );
      },
    );
    if (selected == null || !mounted) return;
    setState(() => _selectedPlayer = selected);
  }

  /// 下の帯。左に休憩の人（3行まで）、右に「作り直す」と「次の試合」。
  /// 休憩欄とボタンを1つの帯にまとめ、コートの表示を広く取る。
  Widget _buildRoundActions(Session session, ColorScheme colorScheme) {
    final isActionBlocked =
        _sessionNotifier.isGenerating || _isActionCoolingDown;
    return Material(
      color: colorScheme.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colorScheme.outlineVariant, width: 1.5),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            // 下のタブ（右端は「その他」）と押し間違えないよう、タブとの間を空け、
            // 「次の試合」は少し大きめにする。
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                children: [
                  Expanded(
                    child: session.restingPlayers.isEmpty
                        ? const SizedBox.shrink()
                        : RestingContainer(
                            session: session,
                            scale: 1,
                            maxWidth: constraints.maxWidth,
                            maxLines: 3,
                            framed: false,
                            selectedPlayerId: _selectedPlayer?.id,
                            onPlayerTap: (p) => _handleTap(session, p),
                            onPlayerLongPress: (p) =>
                                setState(() => _selectedPlayer = p),
                            pool: _sessionNotifier
                                .getPlayerStatsPoolUpToSession(session.index),
                          ),
                  ),
                  IconButton(
                    tooltip: _resolveRoundActionTooltip(isRecalc: true),
                    onPressed:
                        isActionBlocked ? null : () => _showSettings(true),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Tooltip(
                    message: _resolveRoundActionTooltip(isRecalc: false),
                    child: FilledButton.icon(
                      // 文字の見た目はテーマのまま（textStyle を差し替えると
                      // 日本語フォントが外れて文字化けする）。大きさだけ変える。
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed:
                          isActionBlocked ? null : () => _showSettings(false),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('次の試合'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _resolveRoundActionTooltip({required bool isRecalc}) {
    if (_sessionNotifier.isGenerating) {
      return '組み合わせを計算中です。完了までお待ちください';
    }
    if (_isActionCoolingDown) {
      return '連続実行を防ぐため、少し待ってから操作してください';
    }
    return isRecalc ? 'この試合を作り直す' : '試合を作成';
  }

  void _handleTap(Session session, Player p) async {
    if (_selectedPlayer == null) {
      // 札に収まらず省略した名前は、押すとフルネームを出す。
      if (CourtLayout.nameWidthUnits(p.name) > CourtLayout.maxNameLength) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(p.name)));
      }
      return;
    }
    var changes = const <CourtTypeChange>[];
    if (_selectedPlayer!.id != p.id) {
      changes =
          await _sessionNotifier.swapPlayers(session, _selectedPlayer!, p);
    }
    if (!mounted) return;
    setState(() => _selectedPlayer = null);
    // 男女の構成が変わって試合タイプが変わったコートだけ知らせる。
    if (changes.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(changes.map((c) => c.message).join('\n'))),
        );
    }
  }

  void _showSettings(bool isRecalc) async {
    // 「元に戻す」の通知が出ていたら、作成の前に閉じる。
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final targetIndexBefore = _currentIndex;
    final selection = await showDialog<MatchSettingsSelection>(
      context: context,
      builder: (context) => MatchSettingsDialog(
        notifier: _sessionNotifier,
        isRecalc: isRecalc,
        currentSession:
            isRecalc ? _sessionNotifier.sessions[_currentIndex!] : null,
      ),
    );
    if (selection == null || !mounted) return;

    try {
      if (isRecalc) {
        final sessionIndex =
            _sessionNotifier.sessions[targetIndexBefore!].index;
        try {
          await _sessionNotifier.recalculateSession(
            sessionIndex,
            selection.settings,
            recommendation: selection.recommendation,
            specifiedRestIds: selection.specifiedRestIds,
          );
        } on ApprovedRestUnavailable catch (error) {
          if (!mounted) return;
          final retry = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('承認した休みを引き継げません'),
              content: Text(
                '承認した連続休みを維持すると、今の設定では試合を作れません。'
                '\n${error.reason}\n\n通常案で作り直しますか？',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('キャンセル'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('通常案で作り直す'),
                ),
              ],
            ),
          );
          if (retry != true || !mounted) return;
          await _sessionNotifier.recalculateSession(
            sessionIndex,
            selection.settings,
            recommendation: selection.recommendation,
            specifiedRestIds: selection.specifiedRestIds,
            keepApprovedRests: false,
          );
        }
        _updateIndexSafely(targetIndex: targetIndexBefore);
      } else {
        final newIndex = await _sessionNotifier.generateSessionWithSettings(
          selection.settings,
          recommendation: selection.recommendation,
          specifiedRestIds: selection.specifiedRestIds,
          confirmRotationException: _confirmMatchAlternatives,
          confirmChildcareException: _confirmMatchAlternatives,
        );
        if (newIndex == null || !mounted) return;
        _updateIndexSafely(targetIndex: _sessionNotifier.sessions.length - 1);
      }
      await _notifyGenerationCompleted();
      _startActionCooldown();
    } catch (e) {
      _showError(e.toString());
    }
  }

  Future<bool?> _confirmMatchAlternatives(
    List<Game> normal,
    List<Game> alternative,
    List<AdditionalRest> additionalRests,
  ) {
    if (!mounted) return Future.value(null);
    final normalPreview = _sessionNotifier.previewMatchHistory(normal);
    final alternativePreview =
        _sessionNotifier.previewMatchHistory(alternative);
    return showDialog<bool>(
      context: context,
      builder: (context) => MatchAlternativesDialog(
        normal: normalPreview,
        alternative: alternativePreview,
        additionalRests: additionalRests,
      ),
    );
  }

  void _startActionCooldown() {
    _cooldownTimer?.cancel();
    if (!mounted) return;
    setState(() => _isActionCoolingDown = true);
    _cooldownTimer = Timer(_kPostGenerateCooldown, () {
      if (!mounted) return;
      setState(() => _isActionCoolingDown = false);
    });
  }

  Future<void> _notifyGenerationCompleted() async {
    if (!mounted) return;
    await HapticFeedback.selectionClick();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('組み合わせの作成が完了しました'),
          duration: Duration(milliseconds: 1200),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _showError(String m) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.error_outline,
                  color: Theme.of(context).colorScheme.error),
              SizedBox(width: 12),
              Text('エラー', style: TextStyle(fontWeight: FontWeight.w900))
            ],
          ),
          content: Text(m),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK',
                    style:
                        TextStyle(fontWeight: FontWeight.w900, fontSize: 18)))
          ],
        ),
      );

  Future<void> _showClearConfirm(BuildContext context) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('全履歴を削除',
              style: TextStyle(fontWeight: FontWeight.w900)),
          content: const Text('これまでの全ての試合履歴が削除されます。よろしいですか？'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('キャンセル',
                    style:
                        TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _showFinalClearConfirm(context);
              },
              child: Text(
                'クリアする',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w900,
                    fontSize: 18),
              ),
            ),
          ],
        ),
      );

  Future<void> _showFinalClearConfirm(BuildContext context) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.errorContainer,
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded,
                  color: Theme.of(context).colorScheme.error),
              const SizedBox(width: 12),
              const Text('最終確認', style: TextStyle(fontWeight: FontWeight.w900)),
            ],
          ),
          content: const Text(
            '本当に全ての履歴を削除してよろしいですか？',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('やめる',
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w900,
                      fontSize: 18)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () async {
                Navigator.pop(ctx); // ダイアログを閉じる
                await _sessionNotifier.clearHistory();
                _updateIndexSafely();
              },
              child: const Text(
                '削除',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
              ),
            ),
          ],
        ),
      );

  Future<void> _deleteSessionWithUndo(int sessionIndex) async {
    await _sessionNotifier.deleteSession(sessionIndex);
    if (!mounted) return;
    _updateIndexSafely(targetIndex: _currentIndex);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('第$sessionIndex試合を削除しました'),
          behavior: SnackBarBehavior.floating,
          // ボタン付きの通知は、指定しないと閉じるまで残り続ける。
          persist: false,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: '元に戻す',
            onPressed: () async {
              await _sessionNotifier.revertToPreviousState();
              if (!mounted) return;
              _updateIndexSafely(targetIndex: sessionIndex - 1);
            },
          ),
        ),
      );
  }

  Future<void> _undoLastConfirm(BuildContext context) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            '一個前の状態に戻す',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          content: const Text(
            '本当に戻していいですか？\n直前の操作（削除・生成・編集など）を取り消します。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'キャンセル',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
              ),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _sessionNotifier.revertToPreviousState();
                _updateIndexSafely();
              },
              child: Text(
                '戻す',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
      );

  void _showUndoLastConfirm(BuildContext context) {
    _undoLastConfirm(context);
  }
}
