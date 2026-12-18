import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
import '../../domain/entities/player.dart';
import '../../domain/entities/player_with_stats.dart';
import '../../domain/services/attendance_image_matcher.dart';
import '../../domain/services/practice_prep.dart';
import '../di/app_scope.dart';
import '../notifiers/player_notifier.dart';
import '../notifiers/session_notifier.dart';
import '../services/practice_prep_link.dart';
import '../services/text_recognition.dart';
import '../settings/app_settings.dart';
import '../theme/app_theme.dart';
import '../theme/app_colors.dart';
import '../widgets/image_attendance_dialog.dart';
import '../widgets/player_list_widgets.dart';

part 'player_list_bulk_dialogs.dart';
part 'player_list_edit_dialog.dart';
part 'player_list_image_attendance.dart';
part 'player_list_member_menu.dart';
part 'player_list_practice_prep.dart';
part 'player_list_status_sheet.dart';

const _kUiAnimationDuration = Duration(milliseconds: 180);
const _kUiAnimationCurve = Curves.easeOutCubic;

class PlayerListScreen extends StatefulWidget {
  const PlayerListScreen({super.key});

  @override
  State<PlayerListScreen> createState() => _PlayerListScreenState();
}

class _PlayerListScreenState extends State<PlayerListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<String> _searchQueryNotifier = ValueNotifier<String>('');

  late final PlayerNotifier _playerNotifier;
  late final SessionNotifier _sessionNotifier;
  bool _providersBound = false;
  int? _cachedPoolHash;
  String? _cachedQuery;
  _MemoizedPlayerListData? _cachedPlayerListData;
  List<_PlayerSearchIndexEntry>? _cachedSearchIndex;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _openPendingPracticePrep());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_providersBound) return;
    final scope = AppScope.of(context);
    _playerNotifier = scope.playerNotifier;
    _sessionNotifier = scope.sessionNotifier;
    _providersBound = true;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchQueryNotifier.dispose();
    super.dispose();
  }

  Future<void> _handleExportClipboard() async {
    await _playerNotifier.exportPlayersToClipboard();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('クリップボードにコピーしました')));
    }
  }

  Future<void> _handleImportClipboard() async {
    final message = await _playerNotifier.importPlayersFromClipboard();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _handleExportFile(String format) async {
    await _playerNotifier.exportPlayersToFile(format);
  }

  Future<void> _handleImportFile() async {
    final message = await _playerNotifier.importPlayersFromFile();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _showImportOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.paste),
              title: const Text('クリップボードから追加'),
              onTap: () {
                Navigator.pop(context);
                _handleImportClipboard();
              },
            ),
            ListTile(
              leading: const Icon(Icons.file_open),
              title: const Text('ファイルから読み込む'),
              onTap: () {
                Navigator.pop(context);
                _handleImportFile();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showExportOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('クリップボードへコピー'),
              onTap: () {
                Navigator.pop(context);
                _handleExportClipboard();
              },
            ),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('JSONファイルで保存'),
              onTap: () {
                Navigator.pop(context);
                _handleExportFile('json');
              },
            ),
            ListTile(
              leading: const Icon(Icons.grid_on),
              title: const Text('CSVファイルで保存'),
              onTap: () {
                Navigator.pop(context);
                _handleExportFile('csv');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('メンバー'),
        centerTitle: true,
        actions: [
          ValueListenableBuilder<AppSettings>(
            valueListenable: appSettings,
            builder: (context, settings, _) =>
                settings.imageAttendance && const TextRecognition().isAvailable
                    ? IconButton(
                        icon: const Icon(Icons.image_search),
                        tooltip: '画像から参加を設定',
                        onPressed: () => _startImageAttendance(context),
                      )
                    : const SizedBox.shrink(),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '新規追加',
            onPressed: () => _showAddMemberTypeSelector(context),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'prep') {
                _showPracticePrepInput(context);
              }
              if (value == 'delete') {
                _showBulkDeleteDialog(context);
              }
              if (value == 'import') {
                _showImportOptions(context);
              }
              if (value == 'export') {
                _showExportOptions(context);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'prep',
                child: ListTile(
                  leading: Icon(Icons.checklist),
                  title: Text('練習準備を入れる'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.playlist_remove_outlined),
                  title: Text('メンバーを一括削除'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                  value: 'import',
                  child: ListTile(
                      leading: Icon(Icons.file_upload_outlined),
                      title: Text('メンバー一覧を読み込む'),
                      contentPadding: EdgeInsets.zero)),
              const PopupMenuItem(
                  value: 'export',
                  child: ListTile(
                      leading: Icon(Icons.file_download_outlined),
                      title: Text('メンバー一覧を書き出す'),
                      contentPadding: EdgeInsets.zero)),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFixedHeader(theme),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                _playerNotifier,
                _sessionNotifier,
                _searchQueryNotifier,
              ]),
              builder: (context, _) {
                final pool = _sessionNotifier.playerStatsPool;
                if (pool.all.isEmpty) {
                  return _buildEmptyState();
                }
                final memoized = _getMemoizedPlayerListData(
                  allPlayers: pool.all,
                  query: _searchQueryNotifier.value,
                );
                return _buildPlayerList(
                  data: memoized,
                  totalCount: pool.all.length,
                  theme: theme,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFixedHeader(ThemeData theme) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          0,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final contentWidth =
                constraints.maxWidth.clamp(0.0, 1100.0).toDouble();
            return Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: contentWidth,
                child: _buildSearchField(theme),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'メンバーが登録されていません',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            // 主な操作はボタン1つにして、ほかの登録方法は文字で添える。
            FilledButton(
              onPressed: () => _showAddEditDialog(context),
              style: FilledButton.styleFrom(minimumSize: const Size(220, 50)),
              child: const Text('メンバーを登録'),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  onPressed: () => _showBulkAddDialog(context),
                  child: const Text('まとめて登録'),
                ),
                TextButton(
                  onPressed: () => _showImportOptions(context),
                  child: const Text('ファイルから読み込む'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerList({
    required _MemoizedPlayerListData data,
    required int totalCount,
    required ThemeData theme,
  }) {
    final isSearching = _searchQueryNotifier.value.isNotEmpty;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bool useSingleColumn = screenWidth < 900;

    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = constraints.maxWidth.clamp(0.0, 1100.0).toDouble();
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: contentWidth,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm,
                  AppSpacing.lg, AppSpacing.fabBottomOffset + AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isSearching) ...[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '検索 ${data.filteredPool.length}件 ｜ 本日の参加 ${data.totalActiveCount}人',
                        maxLines: 1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: data.filteredPool.isEmpty
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  _buildTodayMemberHeader(
                    data.activeMales.length,
                    data.activeFemales.length,
                    isSearching: isSearching,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (data.activeMales.isNotEmpty ||
                      data.activeFemales.isNotEmpty) ...[
                    useSingleColumn
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (data.activeMales.isNotEmpty) ...[
                                GenderLabel(
                                  label: '男性 ${data.activeMales.length}名',
                                  color: AppColors.male,
                                ),
                                const SizedBox(height: 8),
                                _buildWrap(data.activeMales, showStats: true),
                                const SizedBox(height: 16),
                              ],
                              if (data.activeFemales.isNotEmpty) ...[
                                GenderLabel(
                                  label: '女性 ${data.activeFemales.length}名',
                                  color: AppColors.female,
                                ),
                                const SizedBox(height: 8),
                                _buildWrap(data.activeFemales, showStats: true),
                              ],
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (data.activeMales.isNotEmpty) ...[
                                      GenderLabel(
                                        label: '男性 ${data.activeMales.length}名',
                                        color: AppColors.male,
                                      ),
                                      const SizedBox(height: 8),
                                      _buildWrap(data.activeMales,
                                          showStats: true),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (data.activeFemales.isNotEmpty) ...[
                                      GenderLabel(
                                        label:
                                            '女性 ${data.activeFemales.length}名',
                                        color: AppColors.female,
                                      ),
                                      const SizedBox(height: 8),
                                      _buildWrap(data.activeFemales,
                                          showStats: true),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      child: Divider(),
                    ),
                  ],
                  _buildAllMembersHeader(
                    totalCount: isSearching ? null : totalCount,
                  ),
                  const SizedBox(height: 16),
                  AnimatedSwitcher(
                    duration: _kUiAnimationDuration,
                    reverseDuration: _kUiAnimationDuration,
                    switchInCurve: _kUiAnimationCurve,
                    switchOutCurve: _kUiAnimationCurve,
                    transitionBuilder: (child, animation) {
                      final offsetAnimation = Tween<Offset>(
                        begin: const Offset(0.0, 0.03),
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
                    child: data.filteredPool.isEmpty
                        ? Padding(
                            key: const ValueKey('empty-search-result'),
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xl + AppSpacing.sm,
                            ),
                            child: Center(
                              child: Text(
                                '該当するメンバーが見つかりません',
                                style: TextStyle(
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                            ),
                          )
                        : data.hasSearchQuery
                            ? _buildWrap(
                                data.filteredPool,
                                key: const ValueKey('search-results-list'),
                                showCheckbox: true,
                              )
                            : _buildGroupedMembersSection(
                                useSingleColumn: useSingleColumn,
                                groupedMales: data.groupedMales,
                                maleLabels: data.maleLabels,
                                groupedFemales: data.groupedFemales,
                                femaleLabels: data.femaleLabels,
                                theme: theme,
                              ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchField(ThemeData theme) {
    return ValueListenableBuilder<String>(
      valueListenable: _searchQueryNotifier,
      builder: (context, searchQuery, _) {
        return TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: '名前・よみがなで検索...',
            suffixIcon: searchQuery.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _searchController.clear();
                      _searchQueryNotifier.value = '';
                    },
                    icon: const Icon(Icons.close),
                    tooltip: '検索をクリア',
                  ),
          ),
          onChanged: (value) {
            _searchQueryNotifier.value = value.trim();
          },
        );
      },
    );
  }

  List<_PlayerSearchIndexEntry> _buildSearchIndex(
    List<PlayerWithStats> allPlayers,
    int poolHash,
  ) {
    if (_cachedPoolHash == poolHash && _cachedSearchIndex != null) {
      return _cachedSearchIndex!;
    }

    final index = allPlayers
        .map(
          (playerWithStats) => _PlayerSearchIndexEntry(
            playerWithStats: playerWithStats,
            nameIndex: _normalizeSearchText(playerWithStats.player.name),
            yomiganaIndex:
                _normalizeSearchText(playerWithStats.player.yomigana),
          ),
        )
        .toList(growable: false);
    _cachedSearchIndex = index;
    return index;
  }

  int _calculateMatchScore({
    required String normalizedQuery,
    required String nameIndex,
    required String yomiganaIndex,
  }) {
    int scoreForTarget(String target) {
      if (target.isEmpty || normalizedQuery.isEmpty) return 0;
      if (target.startsWith(normalizedQuery)) {
        return 200 + normalizedQuery.length;
      }
      if (target.contains(normalizedQuery)) {
        return 100 + normalizedQuery.length;
      }
      return 0;
    }

    final nameScore = scoreForTarget(nameIndex);
    final yomiganaScore = scoreForTarget(yomiganaIndex);
    if (nameScore == 0 && yomiganaScore == 0) return 0;
    final bothMatchBonus = nameScore > 0 && yomiganaScore > 0 ? 10 : 0;
    return (nameScore > yomiganaScore ? nameScore : yomiganaScore) +
        bothMatchBonus;
  }

  String _normalizeSearchText(String input) {
    if (input.isEmpty) return '';

    final widthNormalized = input
        .replaceAllMapped(
            RegExp(r'[！-～]'),
            (match) =>
                String.fromCharCode(match.group(0)!.codeUnitAt(0) - 0xFEE0))
        .replaceAll('　', ' ')
        .toLowerCase();

    final kanaNormalized = String.fromCharCodes(
      widthNormalized.runes.map((rune) {
        if (rune >= 0x30A1 && rune <= 0x30F6) {
          return rune - 0x60;
        }
        return rune;
      }),
    );

    return kanaNormalized.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  _MemoizedPlayerListData _getMemoizedPlayerListData({
    required List<PlayerWithStats> allPlayers,
    required String query,
  }) {
    final poolHash = Object.hashAll(allPlayers);
    if (_cachedPoolHash == poolHash &&
        _cachedQuery == query &&
        _cachedPlayerListData != null) {
      return _cachedPlayerListData!;
    }

    final normalizedQuery = _normalizeSearchText(query);
    final searchIndex = _buildSearchIndex(allPlayers, poolHash);

    final filteredPlayers = normalizedQuery.isEmpty
        ? (List<PlayerWithStats>.from(allPlayers)
          ..sort((a, b) => a.player.yomigana.compareTo(b.player.yomigana)))
        : (searchIndex
                .map(
                  (entry) => (
                    playerWithStats: entry.playerWithStats,
                    score: _calculateMatchScore(
                      normalizedQuery: normalizedQuery,
                      nameIndex: entry.nameIndex,
                      yomiganaIndex: entry.yomiganaIndex,
                    ),
                  ),
                )
                .where((entry) => entry.score > 0)
                .toList(growable: false)
              ..sort((a, b) {
                final scoreCompare = b.score.compareTo(a.score);
                if (scoreCompare != 0) return scoreCompare;
                return a.playerWithStats.player.yomigana
                    .compareTo(b.playerWithStats.player.yomigana);
              }))
            .map((entry) => entry.playerWithStats)
            .toList(growable: false);

    final activeMales = filteredPlayers
        .where((p) => p.player.isActive && p.player.gender == Gender.male)
        .toList()
      ..sort((a, b) => a.player.yomigana.compareTo(b.player.yomigana));
    final activeFemales = filteredPlayers
        .where((p) => p.player.isActive && p.player.gender == Gender.female)
        .toList()
      ..sort((a, b) => a.player.yomigana.compareTo(b.player.yomigana));

    final groupedMales = _getGrouped(
      filteredPlayers.where((p) => p.player.gender == Gender.male).toList(),
    );
    final groupedFemales = _getGrouped(
      filteredPlayers.where((p) => p.player.gender == Gender.female).toList(),
    );

    final maleLabels = groupedMales.keys.toList()
      ..sort((a, b) => _labelOrder(a).compareTo(_labelOrder(b)));
    final femaleLabels = groupedFemales.keys.toList()
      ..sort((a, b) => _labelOrder(a).compareTo(_labelOrder(b)));

    final memoized = _MemoizedPlayerListData(
      filteredPool: filteredPlayers,
      totalActiveCount: allPlayers.where((p) => p.player.isActive).length,
      activeMales: activeMales,
      activeFemales: activeFemales,
      groupedMales: groupedMales,
      groupedFemales: groupedFemales,
      maleLabels: maleLabels,
      femaleLabels: femaleLabels,
      hasSearchQuery: normalizedQuery.isNotEmpty,
    );
    _cachedPoolHash = poolHash;
    _cachedQuery = query;
    _cachedPlayerListData = memoized;
    return memoized;
  }

  Widget _buildAllMembersHeader({required int? totalCount}) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        const AppSectionHeader(title: '全メンバー', subtitle: '五十音順'),
        if (totalCount != null)
          Text(
            '$totalCount件',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  Map<String, List<PlayerWithStats>> _getGrouped(
      List<PlayerWithStats> players) {
    final grouped = <String, List<PlayerWithStats>>{};
    for (final p in players) {
      final label = _getIndexLabel(p.player.yomigana);
      grouped.putIfAbsent(label, () => []).add(p);
    }
    return grouped;
  }

  Widget _buildTodayMemberHeader(
    int activeMalesCount,
    int activeFemalesCount, {
    required bool isSearching,
  }) {
    final totalCount = activeMalesCount + activeFemalesCount;
    // 一括変更は見出しの右端に置く。
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: AppSectionHeader(
            title: isSearching ? '該当する参加者' : '本日の参加メンバー',
            subtitle: '計$totalCount名 (男$activeMalesCount 女$activeFemalesCount)',
            titleTrailing: isSearching ? null : _buildTodayStatusButton(),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        TextButton(
          onPressed: () => _showBulkParticipationTypeSelector(context),
          child: const Text('参加を一括変更'),
        ),
      ],
    );
  }

  Widget _buildGroupedList(Map<String, List<PlayerWithStats>> grouped,
      List<String> labels, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: labels.map((label) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(
                  left: AppSpacing.xs, bottom: AppSpacing.sm),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: theme.colorScheme.primary.withAlpha(153), // alpha 0.6
                ),
              ),
            ),
            _buildWrap(grouped[label]!, showCheckbox: true),
            const SizedBox(height: 24),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildGroupedMembersSection({
    required bool useSingleColumn,
    required Map<String, List<PlayerWithStats>> groupedMales,
    required List<String> maleLabels,
    required Map<String, List<PlayerWithStats>> groupedFemales,
    required List<String> femaleLabels,
    required ThemeData theme,
  }) {
    return AnimatedSwitcher(
      duration: _kUiAnimationDuration,
      reverseDuration: _kUiAnimationDuration,
      switchInCurve: _kUiAnimationCurve,
      switchOutCurve: _kUiAnimationCurve,
      transitionBuilder: (child, animation) {
        final offsetAnimation = Tween<Offset>(
          begin: const Offset(0.0, 0.02),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offsetAnimation, child: child),
        );
      },
      child: useSingleColumn
          ? Column(
              key: const ValueKey('grouped-single-column'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildGroupedList(groupedMales, maleLabels, theme),
                const SizedBox(height: 8),
                _buildGroupedList(groupedFemales, femaleLabels, theme),
              ],
            )
          : Row(
              key: const ValueKey('grouped-two-columns'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildGroupedList(groupedMales, maleLabels, theme),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildGroupedList(groupedFemales, femaleLabels, theme),
                ),
              ],
            ),
    );
  }

  Widget _buildWrap(
    List<PlayerWithStats> players, {
    Key? key,
    bool showCheckbox = false,
    bool showStats = false,
  }) {
    const spacing = 10.0;
    Widget chip(PlayerWithStats p) => GestureDetector(
          onSecondaryTap: () => _showPlayerQuickMenu(context, p.player),
          child: PlayerChip(
            playerWithStats: p,
            onTap: () {
              _showActivateDeactivateDialog(context, p.player);
            },
            onLongPress: () => _showPlayerQuickMenu(context, p.player),
            // パソコンでは長押しがしにくいので、名前の横の … からも開ける。
            onOpenMenu: () => _showPlayerQuickMenu(context, p.player),
            showCheckbox: showCheckbox,
            showStats: showStats,
          ),
        );

    if (!showStats) {
      return Wrap(
        key: key,
        spacing: spacing,
        runSpacing: spacing,
        children: players.map(chip).toList(),
      );
    }

    // 回数を出す札は同じ幅にそろえ、右端にすき間を残さず行いっぱいに並べる。
    return LayoutBuilder(
      key: key,
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns =
            ((width + spacing) / (PlayerChip.statsMinWidth + spacing))
                .floor()
                .clamp(1, 99);
        final chipWidth = (width - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: players
              .map((p) => SizedBox(width: chipWidth, child: chip(p)))
              .toList(),
        );
      },
    );
  }

  String _getIndexLabel(String yomigana) {
    if (yomigana.isEmpty) return '#';
    final firstChar = yomigana.substring(0, 1);
    const mapping = {
      'あ': 'あ',
      'い': 'あ',
      'う': 'あ',
      'え': 'あ',
      'お': 'あ',
      'か': 'か',
      'き': 'か',
      'く': 'か',
      'け': 'か',
      'こ': 'か',
      'さ': 'さ',
      'し': 'さ',
      'す': 'さ',
      'せ': 'さ',
      'そ': 'さ',
      'た': 'た',
      'ち': 'た',
      'つ': 'た',
      'て': 'た',
      'と': 'た',
      'な': 'な',
      'に': 'な',
      'ぬ': 'な',
      'ね': 'な',
      'の': 'な',
      'は': 'は',
      'ひ': 'は',
      'ふ': 'は',
      'へ': 'は',
      'ほ': 'は',
      'ま': 'ま',
      'み': 'ま',
      'む': 'ま',
      'め': 'ま',
      'も': 'ま',
      'や': 'や',
      'ゆ': 'や',
      'よ': 'や',
      'ら': 'ら',
      'り': 'ら',
      'る': 'ら',
      'れ': 'ら',
      'ろ': 'ら',
      'わ': 'わ',
      'を': 'わ',
      'ん': 'わ',
      'が': 'か',
      'ぎ': 'か',
      'ぐ': 'か',
      'げ': 'か',
      'ご': 'か',
      'ざ': 'さ',
      'じ': 'さ',
      'ず': 'さ',
      'ぜ': 'さ',
      'ぞ': 'さ',
      'だ': 'た',
      'ぢ': 'た',
      'づ': 'た',
      'で': 'た',
      'ど': 'た',
      'ば': 'は',
      'び': 'は',
      'ぶ': 'は',
      'べ': 'は',
      'ぼ': 'は',
      'ぱ': 'は',
      'ぴ': 'は',
      'ぷ': 'は',
      'ぺ': 'は',
      'ぽ': 'は',
    };
    return mapping[firstChar] ??
        (RegExp(r'^[a-zA-Z]').hasMatch(firstChar)
            ? firstChar.toUpperCase()
            : '#');
  }

  int _labelOrder(String label) {
    const order = 'あかさたなはまやらわ';
    final index = order.indexOf(label);
    if (index != -1) return index;
    if (RegExp(r'^[A-Z]$').hasMatch(label)) return 100 + label.codeUnitAt(0);
    return 1000;
  }
}

class _MemoizedPlayerListData {
  final List<PlayerWithStats> filteredPool;
  final int totalActiveCount;
  final List<PlayerWithStats> activeMales;
  final List<PlayerWithStats> activeFemales;
  final Map<String, List<PlayerWithStats>> groupedMales;
  final Map<String, List<PlayerWithStats>> groupedFemales;
  final List<String> maleLabels;
  final List<String> femaleLabels;
  final bool hasSearchQuery;

  const _MemoizedPlayerListData({
    required this.filteredPool,
    required this.totalActiveCount,
    required this.activeMales,
    required this.activeFemales,
    required this.groupedMales,
    required this.groupedFemales,
    required this.maleLabels,
    required this.femaleLabels,
    required this.hasSearchQuery,
  });
}

class _PlayerSearchIndexEntry {
  const _PlayerSearchIndexEntry({
    required this.playerWithStats,
    required this.nameIndex,
    required this.yomiganaIndex,
  });

  final PlayerWithStats playerWithStats;
  final String nameIndex;
  final String yomiganaIndex;
}
