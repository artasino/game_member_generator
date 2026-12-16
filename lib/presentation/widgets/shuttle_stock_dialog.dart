import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

import '../../domain/entities/player.dart';
import '../../domain/entities/shuttle_stock.dart';
import '../../domain/repository/shuttle_stock_repository.dart';
import '../theme/app_colors.dart';
import 'payer_picker.dart';

/// 3桁ごとに区切る（1500 → 1,500）。
String _grouped(num value) => value
    .round()
    .toString()
    .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

class ShuttleStockDialog extends StatefulWidget {
  final ShuttleStockRepository repository;
  final List<Player> activePlayers;
  final bool isSelectionMode;

  const ShuttleStockDialog({
    super.key,
    required this.repository,
    required this.activePlayers,
    this.isSelectionMode = false,
  });

  @override
  State<ShuttleStockDialog> createState() => _ShuttleStockDialogState();
}

class _ShuttleStockDialogState extends State<ShuttleStockDialog> {
  late Future<List<ShuttleStock>> _stocksFuture;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _stocksFuture = widget.repository.getAll();
    });
  }

  void _showAddEditDialog({ShuttleStock? stock}) {
    final nameController = TextEditingController(text: stock?.name);
    final priceController =
        TextEditingController(text: stock?.unitPrice.toStringAsFixed(0));
    String? selectedPayerId = stock?.payerId;
    bool isPerDozen = stock?.isPerDozen ?? true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Padding(
          padding: EdgeInsets.fromLTRB(
              24, 8, 24, MediaQuery.of(context).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(stock == null ? '在庫を登録' : '在庫を編集',
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.5,
                              )),
                  const Spacer(),
                  if (stock != null)
                    TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor: AppColors.danger),
                      child: const Text('削除'),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('削除の確認'),
                            content: Text('「${stock.name}」を削除しますか？'),
                            actions: [
                              TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('キャンセル')),
                              TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('削除',
                                      style:
                                          TextStyle(color: AppColors.danger))),
                            ],
                          ),
                        );
                        if (confirm == true && stock.id != null) {
                          await widget.repository.delete(stock.id!);
                          if (!context.mounted) return;
                          Navigator.pop(context);
                          _refresh();
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 24),
              TextField(
                controller: nameController,
                onChanged: (_) => setDialogState(() {}),
                decoration: InputDecoration(
                  labelText: '名称',
                  hintText: '例: ヨネックス エアロセンサ 700',
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: priceController,
                      decoration: const InputDecoration(
                        labelText: '単価',
                        suffixText: '円',
                      ),
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: true, label: Text('ダース')),
                        ButtonSegment(value: false, label: Text('1個')),
                      ],
                      selected: {isPerDozen},
                      onSelectionChanged: (v) =>
                          setDialogState(() => isPerDozen = v.first),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              PayerField(
                label: '購入者（支払った人）',
                players: widget.activePlayers,
                payerId: selectedPayerId,
                onChanged: (id) => setDialogState(() => selectedPayerId = id),
              ),
              const SizedBox(height: 32),
              FilledButton(
                // 名称と単価がそろうまでは押せない（押しても何も起きないのを避ける）。
                onPressed: nameController.text.trim().isEmpty ||
                        (double.tryParse(priceController.text) ?? 0) <= 0
                    ? null
                    : () async {
                        final name = nameController.text.trim();
                        final price =
                            double.tryParse(priceController.text) ?? 0;

                        final newStock = ShuttleStock(
                          id: stock?.id,
                          name: name,
                          unitPrice: price,
                          isPerDozen: isPerDozen,
                          payerId: selectedPayerId,
                          purchaseDate: stock?.purchaseDate ?? DateTime.now(),
                        );

                        await widget.repository.save(newStock);
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        _refresh();
                      },
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.all(16),
                ),
                child: const Text('保存する'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
      title: Row(
        children: [
          const Text('シャトル在庫',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
          const Spacer(),
          TextButton.icon(
            onPressed: () => _showAddEditDialog(),
            icon: const Icon(Icons.add),
            label: const Text('追加'),
          ),
        ],
      ),
      contentPadding: EdgeInsets.zero,
      content: SizedBox(
        width: double.maxFinite,
        // 中身の分だけの高さにする。多いときは 520 までで、中をスクロールする。
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Divider(height: 1),
              Flexible(
                child: FutureBuilder<List<ShuttleStock>>(
                  future: _stocksFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final stocks = snapshot.data ?? [];
                    if (stocks.isEmpty) {
                      return _buildEmptyState();
                    }
                    // 箱には入れず、線で区切った行として並べる。
                    return ListView.separated(
                      shrinkWrap: true,
                      itemCount: stocks.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, index) =>
                          _buildStockRow(stocks[index]),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる',
                style: TextStyle(fontWeight: FontWeight.bold))),
      ],
    );
  }

  Widget _buildStockRow(ShuttleStock stock) {
    final payer =
        widget.activePlayers.where((p) => p.id == stock.payerId).firstOrNull;
    return InkWell(
      onTap: widget.isSelectionMode
          ? () => Navigator.pop(context, stock)
          : () => _showAddEditDialog(stock: stock),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(stock.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  if (payer != null)
                    Text('${payer.name}が購入',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
            Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: '¥${_grouped(stock.unitPrice)}',
                  style: TextStyle(
                    fontFamily: AppFonts.of(context).number,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(
                  text: ' / ${stock.isPerDozen ? 'ダース' : '個'}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ]),
              style: const TextStyle(color: AppColors.text),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    // 見出しの「追加」と同じことをするボタンは重ねて置かない。
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Text(
        'まだ登録されていません。\n'
        '右上の「追加」から、シャトルの名称と単価を登録すると、'
        '出費の追加で選べるようになります。',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.muted, height: 1.6),
      ),
    );
  }
}
