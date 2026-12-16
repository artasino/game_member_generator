import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:game_member_generator/presentation/notifiers/player_notifier.dart';
import 'package:game_member_generator/presentation/notifiers/session_notifier.dart';

import '../../domain/entities/expense_item.dart';
import '../../domain/entities/match_type.dart';
import '../../domain/entities/player.dart';
import '../../domain/entities/shuttle_stock.dart';
import '../../domain/entities/shuttle_usage_record.dart';
import '../../domain/repository/expense_repository.dart';
import '../../domain/repository/shuttle_stock_repository.dart';
import '../../domain/repository/shuttle_usage_repository.dart';
import '../../domain/services/expense_settlement.dart';
import '../di/app_scope.dart';
import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/shuttle_history_dialog.dart';
import '../widgets/shuttle_stock_dialog.dart';

/// 金額を「¥3,000」の形にする。桁区切りがあると離れても読み違えにくい。
String yen(num value) {
  final digits = value.round().abs().toString();
  final grouped =
      digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => ',');
  return '${value.round() < 0 ? '-' : ''}¥$grouped';
}

class ShuttleCalculationScreen extends StatefulWidget {
  final ShuttleUsageRepository shuttleRepository;
  final ShuttleStockRepository stockRepository;
  final ExpenseRepository expenseRepository;

  const ShuttleCalculationScreen({
    super.key,
    required this.shuttleRepository,
    required this.stockRepository,
    required this.expenseRepository,
  });

  @override
  State<StatefulWidget> createState() => ShuttleCalculationPageState();
}

class ShuttleCalculationPageState extends State<ShuttleCalculationScreen> {
  List<ExpenseEntry> _entries = [];

  late final PlayerNotifier _playerNotifier;
  late final SessionNotifier _sessionNotifier;
  bool _providersBound = false;
  bool _useGenderSplit = false;
  DateTime _selectedDate = DateTime.now();

  int? _manualMaleCollection;
  int? _manualFemaleCollection;

  Timer? _saveTimer;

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
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadState() async {
    final state = await widget.expenseRepository.get();
    if (state != null) {
      setState(() {
        _entries = state.entries;
        _useGenderSplit = state.useGenderSplit;
        _manualMaleCollection = state.manualMaleCollection;
        _manualFemaleCollection = state.manualFemaleCollection;
      });
    } else {
      setState(() {
        _entries = [];
      });
    }
  }

  void _persistState() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), () {
      final state = ExpenseCalculationState(
        entries: _entries,
        useGenderSplit: _useGenderSplit,
        manualMaleCollection: _manualMaleCollection,
        manualFemaleCollection: _manualFemaleCollection,
      );
      widget.expenseRepository.save(state);
    });
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _persistState();
  }

  Future<bool> _saveRecord() async {
    final sessions = _sessionNotifier.sessions;
    final Map<MatchType, int> typeCounts = {};
    for (var s in sessions) {
      for (var g in s.games) {
        typeCounts[g.type] = (typeCounts[g.type] ?? 0) + 1;
      }
    }

    final totalShuttles = _entries
        .where((e) => e.type == ExpenseType.shuttle)
        .fold(0, (sum, e) => sum + e.shuttleCount);

    if (totalShuttles == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('シャトルの使用数が0です')),
      );
      return false;
    }

    try {
      await widget.shuttleRepository.save(ShuttleUsageRecord(
        date: _selectedDate,
        totalShuttles: totalShuttles,
        matchTypeCounts: typeCounts,
      ));
    } catch (_) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('保存に失敗しました。もう一度お試しください')),
      );
      return false;
    }

    if (!mounted) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('消費記録を保存しました')),
    );
    return true;
  }

  void _showHistory() {
    showDialog(
      context: context,
      builder: (context) =>
          ShuttleHistoryDialog(repository: widget.shuttleRepository),
    );
  }

  void _showStockManager() {
    showDialog(
      context: context,
      builder: (context) => ShuttleStockDialog(
        repository: widget.stockRepository,
        activePlayers:
            _playerNotifier.players.where((p) => p.isActive).toList(),
      ),
    );
  }

  Future<ShuttleStock?> _pickStock() async {
    final activePlayers =
        _playerNotifier.players.where((p) => p.isActive).toList();
    return showDialog<ShuttleStock>(
      context: context,
      builder: (context) => ShuttleStockDialog(
        repository: widget.stockRepository,
        activePlayers: activePlayers,
        isSelectionMode: true,
      ),
    );
  }

  Future<void> _showAddExpenseTypeSelector() async {
    Widget typeTile(ExpenseType type) => Builder(
          builder: (context) => ListTile(
            leading: Icon(type.icon, color: AppColors.muted),
            title: Text(type == ExpenseType.shuttle ? '消耗品を手入力' : type.label),
            onTap: () => Navigator.pop(context, (type: type, fromStock: false)),
          ),
        );
    final choice =
        await showModalBottomSheet<({ExpenseType type, bool fromStock})>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text('出費の種類', style: Theme.of(context).textTheme.titleLarge),
          ),
          // よく使う順に並べる。場所代、在庫の消耗品、手入力、その他。
          typeTile(ExpenseType.court),
          ListTile(
            leading:
                const Icon(Icons.inventory_2_outlined, color: AppColors.muted),
            title: const Text('消耗品を在庫から選ぶ'),
            subtitle: const Text('名称・単価・支払人を自動入力'),
            onTap: () => Navigator.pop(
              context,
              (type: ExpenseType.shuttle, fromStock: true),
            ),
          ),
          typeTile(ExpenseType.shuttle),
          typeTile(ExpenseType.other),
        ],
      ),
    );
    if (!mounted || choice == null) return;

    final stock = choice.fromStock ? await _pickStock() : null;
    if (!mounted || (choice.fromStock && stock == null)) return;
    await _showNewExpenseEditor(
      ExpenseEntry(
        name: stock?.name ?? choice.type.label,
        type: choice.type,
        unitPrice: stock?.unitPrice ?? 0,
        isPerDozen: stock?.isPerDozen ?? true,
        payerId: stock?.payerId,
      ),
    );
  }

  Future<void> _showNewExpenseEditor(ExpenseEntry draft) async {
    final activePlayers =
        _playerNotifier.players.where((player) => player.isActive).toList();
    final saved = await _showExpenseDetailEditor(draft, activePlayers);
    if (!mounted || saved != true) return;
    setState(() => _entries.add(draft));
  }

  @override
  Widget build(BuildContext context) {
    final activePlayers =
        _playerNotifier.players.where((p) => p.isActive).toList();

    return ListenableBuilder(
      listenable: Listenable.merge([_playerNotifier, _sessionNotifier]),
      builder: (context, _) {
        final totalAmount = _entries.fold(0.0, (sum, item) => sum + item.total);

        return Scaffold(
          appBar: AppBar(
            title: InkWell(
              onTap: _selectDate,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('費用計算', style: AppTheme.appBarTitleStyle),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.calendar_today_outlined,
                            size: 12, color: Colors.white70),
                        const SizedBox(width: 4),
                        Text(
                          '${_selectedDate.year}/${_selectedDate.month}/${_selectedDate.day}',
                          style: AppTheme.appBarSubtitleStyle,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            centerTitle: true,
            actions: [
              PopupMenuButton<String>(
                tooltip: '費用計算メニュー',
                onSelected: (value) async {
                  if (value == 'stock') _showStockManager();
                  if (value == 'history') _showHistory();
                  if (value == 'reset') {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('リセットの確認'),
                        content: const Text('入力した費用をすべて削除してもよろしいですか？'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('キャンセル')),
                          TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('リセット',
                                  style: TextStyle(color: AppColors.danger))),
                        ],
                      ),
                    );
                    if (confirm == true && mounted) {
                      setState(() {
                        _entries.clear();
                        _manualMaleCollection = null;
                        _manualFemaleCollection = null;
                      });
                    }
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'stock',
                    child: ListTile(
                      leading: Icon(Icons.inventory_2_outlined),
                      title: Text('シャトル在庫'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'history',
                    child: ListTile(
                      leading: Icon(Icons.history),
                      title: Text('シャトル消費履歴'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const PopupMenuItem(
                      value: 'reset',
                      child: ListTile(
                          leading: Icon(Icons.refresh, color: AppColors.danger),
                          title: Text('全てリセット',
                              style: TextStyle(color: AppColors.danger)),
                          contentPadding: EdgeInsets.zero)),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              _buildSummaryHeader(totalAmount, activePlayers),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: _entries.isEmpty
                        ? _buildEmptyState()
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 16),
                            itemCount: _entries.length,
                            separatorBuilder: (context, index) =>
                                const Divider(height: 0, indent: 16),
                            itemBuilder: (context, index) =>
                                _buildExpenseCard(index, activePlayers),
                          ),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar:
              _buildFeeNavigationPanel(totalAmount, activePlayers),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('出費はまだありません',
                style: TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.bold,
                    fontSize: 16)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '場所代やシャトル代を入れると、\n'
              'ひとりあたりの金額を計算します。',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton.icon(
              onPressed: _showAddExpenseTypeSelector,
              icon: const Icon(Icons.add),
              label: const Text('出費を追加'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  /// 画面上部に、合計とひとりあたりの集金額を大きく出す。
  /// 均等／男女の切り替えも、この数字のすぐ横に置く。
  Widget _buildSummaryHeader(double totalAmount, List<Player> activePlayers) {
    final theme = Theme.of(context);
    final settlement = calculateExpenseSettlement(
      entries: _entries,
      activePlayers: activePlayers,
      useGenderSplit: _useGenderSplit,
      manualMaleCollection: _manualMaleCollection,
      manualFemaleCollection: _manualFemaleCollection,
      roundingUnit: appSettings.value.roundingUnit,
    );
    final hasEntries = _entries.isNotEmpty;

    final modeSelector = SegmentedButton<bool>(
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: const [
        ButtonSegment(value: false, label: Text('均等')),
        ButtonSegment(value: true, label: Text('男女')),
      ],
      selected: {_useGenderSplit},
      onSelectionChanged: (v) {
        setState(() {
          _useGenderSplit = v.first;
          _manualMaleCollection = null;
          _manualFemaleCollection = null;
        });
      },
    );

    // 集める額だけを大きく出す。見出しは小さな注釈にせず、金額と同じ行に並べる。
    final numberFont = AppFonts.of(context).number;
    Widget amount(String label, String value, Color color) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: '$label ',
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700, color: color)),
              TextSpan(
                  text: value,
                  style: TextStyle(
                      fontFamily: numberFont,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: color)),
            ]),
            maxLines: 1,
            style: const TextStyle(height: 1.2),
          ),
        );

    final perPerson = _useGenderSplit
        ? Wrap(
            spacing: AppSpacing.lg,
            children: [
              amount('男子', yen(settlement.maleCollection), AppColors.male),
              amount('女子', yen(settlement.femaleCollection), AppColors.female),
            ],
          )
        : amount('ひとり', yen(settlement.maleCollection), AppColors.text);

    final totalLine = Text.rich(
      TextSpan(children: [
        const TextSpan(text: '合計 '),
        TextSpan(
            text: yen(totalAmount), style: TextStyle(fontFamily: numberFont)),
        TextSpan(text: '（${activePlayers.length}人）'),
      ]),
      style: const TextStyle(
          fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
            bottom: BorderSide(
                color: theme.colorScheme.outlineVariant, width: 0.5)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: hasEntries
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: perPerson),
                        const SizedBox(width: AppSpacing.md),
                        modeSelector,
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Expanded(child: totalLine),
                        // 集める額と出費の差。精算を開かなくても分かるようにする。
                        if (settlement.balance != 0)
                          Text(
                            settlement.balance > 0
                                ? '余り ${yen(settlement.balance)}'
                                : '不足 ${yen(-settlement.balance)}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: settlement.balance > 0
                                  ? AppColors.positive
                                  : AppColors.danger,
                            ),
                          ),
                      ],
                    ),
                    if (settlement.unallocatedEntries.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          '参加者がいないため配分できない費用があります',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppColors.danger),
                        ),
                      ),
                  ],
                )
              : Center(child: modeSelector),
        ),
      ),
    );
  }

  Widget _buildExpenseCard(int index, List<Player> activePlayers) {
    final entry = _entries[index];
    final theme = Theme.of(context);
    final payer = activePlayers.where((p) => p.id == entry.payerId).firstOrNull;

    // 箱には入れず、線で区切った行として並べる。
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () =>
            _showExpenseDetailEditor(entry, activePlayers, index: index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.name,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 2),
                    Text(
                      payer != null ? '${payer.name}が支払い' : '支払人未設定',
                      style: TextStyle(
                          fontSize: 12,
                          color: payer != null
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.outline),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    yen(entry.total),
                    style: TextStyle(
                      fontFamily: AppFonts.of(context).number,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  if (entry.type == ExpenseType.shuttle)
                    Text(
                      '${entry.shuttleCount}個使用',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeeNavigationPanel(
      double totalAmount, List<Player> activePlayers) {
    final actions = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        OutlinedButton.icon(
          onPressed: _showAddExpenseTypeSelector,
          icon: const Icon(Icons.add),
          label: const Text('出費を追加'),
        ),
        if (_entries.isNotEmpty)
          FilledButton(
            onPressed: () => _showSettlementSheet(totalAmount, activePlayers),
            child: const Text('精算'),
          ),
      ],
    );

    if (_entries.isEmpty) return const SizedBox.shrink();
    return Material(
      color: AppColors.card,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: Align(
            alignment: Alignment.centerRight,
            heightFactor: 1,
            child: actions,
          ),
        ),
      ),
    );
  }

  Future<void> _showSettlementSheet(
      double totalAmount, List<Player> activePlayers) async {
    final entryToEdit = await showModalBottomSheet<ExpenseEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.sheetTop)),
      ),
      builder: (context) => _SettlementSheet(
        totalAmount: totalAmount,
        entries: _entries,
        activePlayers: activePlayers,
        useGenderSplit: _useGenderSplit,
        manualMaleCollection: _manualMaleCollection,
        manualFemaleCollection: _manualFemaleCollection,
        onManualCollectionChanged: (m, f) {
          setState(() {
            _manualMaleCollection = m;
            _manualFemaleCollection = f;
          });
        },
        // 結果の知らせが下に隠れないよう、閉じてから記録する。
        onConfirm: () {
          Navigator.pop(context);
          _saveRecord();
        },
      ),
    );
    if (!mounted || entryToEdit == null) return;
    final index = _entries.indexOf(entryToEdit);
    if (index < 0) return;
    await _showExpenseDetailEditor(entryToEdit, activePlayers, index: index);
  }

  Future<bool?> _showExpenseDetailEditor(
    ExpenseEntry entry,
    List<Player> activePlayers, {
    int? index,
  }) {
    final isAdding = index == null;
    var stockRevision = 0;
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          void update(VoidCallback change) {
            setModalState(change);
            if (!isAdding) setState(() {});
          }

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isAdding ? '${entry.type.label}を追加' : '出費の編集',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    if (index != null)
                      IconButton(
                        tooltip: '削除',
                        onPressed: () {
                          final removed = _entries[index];
                          setState(() => _entries.removeAt(index));
                          Navigator.pop(context);
                          ScaffoldMessenger.of(this.context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(
                              content: Text('「${removed.name}」を削除しました'),
                              action: SnackBarAction(
                                label: '元に戻す',
                                onPressed: () {
                                  if (!mounted) return;
                                  setState(() => _entries.insert(
                                      index.clamp(0, _entries.length),
                                      removed));
                                },
                              ),
                            ));
                        },
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (entry.type == ExpenseType.shuttle) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        flex: 3,
                        child: _modalTextField(
                          key: ValueKey(('unitPrice', stockRevision)),
                          // 新しく追加するときは、最初の数字の欄にすぐ入力できるようにする。
                          autofocus: isAdding && entry.unitPrice <= 0,
                          label: '単価',
                          suffix: '円',
                          initialValue: entry.unitPrice > 0
                              ? entry.unitPrice.toStringAsFixed(0)
                              : '',
                          onChanged: (v) => update(
                            () => entry.unitPrice = double.tryParse(v) ?? 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(value: true, label: Text('ダース')),
                              ButtonSegment(value: false, label: Text('個')),
                            ],
                            selected: {entry.isPerDozen},
                            onSelectionChanged: (v) =>
                                update(() => entry.isPerDozen = v.first),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _modalTextField(
                    autofocus: isAdding && entry.unitPrice > 0,
                    label: '使用数',
                    suffix: '個',
                    initialValue: entry.shuttleCount > 0
                        ? entry.shuttleCount.toString()
                        : '',
                    onChanged: (v) =>
                        update(() => entry.shuttleCount = int.tryParse(v) ?? 0),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      child: const Text('在庫から単価を読み込む'),
                      onPressed: () async {
                        final s = await _pickStock();
                        if (s == null || !context.mounted || !mounted) return;
                        update(() {
                          stockRevision++;
                          entry.name = s.name;
                          entry.unitPrice = s.unitPrice;
                          entry.isPerDozen = s.isPerDozen;
                          entry.payerId = s.payerId;
                        });
                      },
                    ),
                  ),
                ] else ...[
                  _modalTextField(
                    autofocus: isAdding,
                    label: '金額',
                    suffix: '円',
                    initialValue:
                        entry.amount > 0 ? entry.amount.toStringAsFixed(0) : '',
                    onChanged: (v) =>
                        update(() => entry.amount = double.tryParse(v) ?? 0),
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  key: ValueKey(('name', stockRevision)),
                  initialValue: entry.name,
                  decoration: const InputDecoration(
                    labelText: '項目名',
                  ),
                  onChanged: (v) => update(() => entry.name = v),
                ),
                const SizedBox(height: 16),
                const Text(
                  '支払った人',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 50,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: activePlayers.length + 1,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('未設定'),
                            selected: entry.payerId == null,
                            onSelected: (_) =>
                                update(() => entry.payerId = null),
                          ),
                        );
                      }
                      final p = activePlayers[i - 1];
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          // 男女は、ほかの画面と同じく名前の文字の色で見せる。
                          label: Text(
                            p.name,
                            style: TextStyle(
                              color: GenderTheme.getColor(p.gender),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          selected: entry.payerId == p.id,
                          onSelected: (_) => update(() => entry.payerId = p.id),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                if (_useGenderSplit) ...[
                  const SizedBox(height: 20),
                  const Text(
                    '負担する対象',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<SplitTarget>(
                      segments: SplitTarget.values
                          .map(
                            (t) =>
                                ButtonSegment(value: t, label: Text(t.label)),
                          )
                          .toList(),
                      selected: {entry.target},
                      onSelectionChanged: (v) =>
                          update(() => entry.target = v.first),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed:
                        isAdding && (!entry.total.isFinite || entry.total <= 0)
                            ? null
                            : () => Navigator.pop(context, true),
                    child: Text(isAdding ? '追加' : '完了'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _modalTextField({
    Key? key,
    bool autofocus = false,
    required String label,
    required String suffix,
    required String initialValue,
    required Function(String) onChanged,
  }) {
    return TextFormField(
      key: key,
      autofocus: autofocus,
      initialValue: initialValue,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
      ),
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
      onChanged: onChanged,
    );
  }
}

class _SettlementSheet extends StatefulWidget {
  final double totalAmount;
  final List<ExpenseEntry> entries;
  final List<Player> activePlayers;
  final bool useGenderSplit;
  final int? manualMaleCollection;
  final int? manualFemaleCollection;
  final Function(int?, int?) onManualCollectionChanged;
  final VoidCallback onConfirm;

  const _SettlementSheet({
    required this.totalAmount,
    required this.entries,
    required this.activePlayers,
    required this.useGenderSplit,
    required this.manualMaleCollection,
    required this.manualFemaleCollection,
    required this.onManualCollectionChanged,
    required this.onConfirm,
  });

  @override
  State<_SettlementSheet> createState() => _SettlementSheetState();
}

class _SettlementSheetState extends State<_SettlementSheet> {
  late int? _m;
  late int? _f;

  @override
  void initState() {
    super.initState();
    _m = widget.manualMaleCollection;
    _f = widget.manualFemaleCollection;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settlement = calculateExpenseSettlement(
      entries: widget.entries,
      activePlayers: widget.activePlayers,
      useGenderSplit: widget.useGenderSplit,
      manualMaleCollection: _m,
      manualFemaleCollection: _f,
      roundingUnit: appSettings.value.roundingUnit,
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('精算',
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w900)),
              const Spacer(),
              IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close)),
            ],
          ),
          const SizedBox(height: 24),
          _buildSummaryCard(
            theme,
            widget.totalAmount,
            settlement.totalCollection,
            settlement.balance,
          ),
          if (settlement.unallocatedEntries.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              color: theme.colorScheme.errorContainer,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      '未配分の費用 ${yen(settlement.unallocatedAmount)}',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  for (final entry in settlement.unallocatedEntries)
                    ListTile(
                      title: Text('${entry.name} ${yen(entry.total)}'),
                      subtitle: Text(
                        !widget.useGenderSplit ||
                                entry.target == SplitTarget.all
                            ? '参加者がいません'
                            : '${entry.target.label}の参加者がいません',
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => Navigator.pop(context, entry),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 32),
          Text('集金額の設定',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _buildCollectionInput(
            label: widget.useGenderSplit ? '男子の集金額' : '1人あたりの集金額',
            suggested: settlement.maleSuggested,
            value: settlement.maleCollection,
            color: widget.useGenderSplit ? AppColors.male : AppColors.text,
            onChanged: (v) {
              setState(() => _m = int.tryParse(v));
              widget.onManualCollectionChanged(_m, _f);
            },
          ),
          if (widget.useGenderSplit) ...[
            const SizedBox(height: 16),
            _buildCollectionInput(
              label: '女子の集金額',
              suggested: settlement.femaleSuggested,
              value: settlement.femaleCollection,
              color: AppColors.female,
              onChanged: (v) {
                setState(() => _f = int.tryParse(v));
                widget.onManualCollectionChanged(_m, _f);
              },
            ),
          ],
          const SizedBox(height: 32),
          _buildPayerList(settlement.payerTotals),
          // シャトルの使用数があるときだけ、消費の記録を残せる。
          if (_shuttleCount > 0) ...[
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: widget.onConfirm,
                child: Text('シャトル$_shuttleCount個の使用を記録',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                '「シャトル消費履歴」に残ります',
                style:
                    theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ),
          ],
        ],
      ),
    );
  }

  int get _shuttleCount => widget.entries
      .where((e) => e.type == ExpenseType.shuttle)
      .fold(0, (sum, e) => sum + e.shuttleCount);

  Widget _buildSummaryCard(
      ThemeData theme, double total, int collection, double balance) {
    // 箱には入れず、行と線1本で見せる。
    return Column(
      children: [
        _summaryRow('出費の合計', yen(total), AppColors.text),
        const SizedBox(height: 8),
        _summaryRow('集める額', yen(collection), AppColors.text),
        const Divider(height: 24),
        // 集めた額と出費の差を「余り」「不足」と言い切って出す。
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
                balance > 0
                    ? '余り'
                    : balance < 0
                        ? '不足'
                        : '過不足なし',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(
              balance > 0
                  ? '+${yen(balance)}'
                  : balance < 0
                      ? yen(balance)
                      : '¥0',
              style: TextStyle(
                  fontFamily: AppFonts.of(context).number,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: balance > 0
                      ? AppColors.positive
                      : balance < 0
                          ? AppColors.danger
                          : AppColors.text),
            ),
          ],
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.bold, color: color)),
        Text(value,
            style: TextStyle(
                fontFamily: AppFonts.of(context).number,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: color)),
      ],
    );
  }

  Widget _buildCollectionInput({
    required String label,
    required int suggested,
    required int value,
    required Color color,
    required ValueChanged<String> onChanged,
  }) {
    // 箱も色の帯も付けない。男女で分けるときだけ、見出しを男女の色にする。
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: color)),
                const SizedBox(height: 2),
                Text('割り勘 ${yen(suggested)}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.text,
                        )),
              ],
            ),
          ),
          SizedBox(
            width: 120,
            child: TextFormField(
              initialValue: value.toString(),
              keyboardType: TextInputType.number,
              textAlign: TextAlign.end,
              style: TextStyle(
                  fontFamily: AppFonts.of(context).number,
                  fontSize: 22,
                  fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                suffixText: '円',
                // 数字の書体には漢字がないので、「円」は日本語の書体で描く。
                suffixStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                isDense: true,
              ),
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPayerList(Map<String, double> payerTotals) {
    if (payerTotals.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('立て替えた人に渡す額',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppColors.muted)),
        const SizedBox(height: 8),
        ...payerTotals.entries.map((e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(e.key == '未設定' ? '支払った人が未設定' : e.key,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: e.key == '未設定' ? AppColors.muted : null)),
                  Text(yen(e.value),
                      style: TextStyle(
                          fontFamily: AppFonts.of(context).number,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            )),
      ],
    );
  }
}
