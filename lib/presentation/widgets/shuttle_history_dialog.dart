import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'package:game_member_generator/domain/entities/match_type.dart';

import '../../domain/entities/shuttle_usage_record.dart';
import '../../domain/repository/shuttle_usage_repository.dart';
import '../theme/app_colors.dart';

class ShuttleHistoryDialog extends StatefulWidget {
  final ShuttleUsageRepository repository;

  const ShuttleHistoryDialog({super.key, required this.repository});

  @override
  State<ShuttleHistoryDialog> createState() => _ShuttleHistoryDialogState();
}

class _ShuttleHistoryDialogState extends State<ShuttleHistoryDialog> {
  late Future<List<ShuttleUsageRecord>> _historyFuture;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _historyFuture = widget.repository.getAll();
    });
  }

  String _formatDate(DateTime date) {
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _delete(ShuttleUsageRecord record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('削除の確認'),
        content: const Text('この履歴を削除しますか？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('キャンセル')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child:
                  const Text('削除', style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (confirm == true && record.id != null) {
      await widget.repository.delete(record.id!);
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('シャトル消費履歴',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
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
                child: FutureBuilder<List<ShuttleUsageRecord>>(
                  future: _historyFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final history = snapshot.data ?? [];
                    if (history.isEmpty) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: 24, vertical: 32),
                          child: Text(
                            '記録はまだありません。\n'
                            '費用計算の「精算」で、シャトルの使用を記録すると残ります。',
                            textAlign: TextAlign.center,
                            style:
                                TextStyle(color: AppColors.muted, height: 1.6),
                          ),
                        ),
                      );
                    }
                    // 箱には入れず、線で区切った行として並べる。
                    return ListView.separated(
                      shrinkWrap: true,
                      itemCount: history.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, index) =>
                          _buildRecord(history[index]),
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
          child:
              const Text('閉じる', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildRecord(ShuttleUsageRecord record) {
    final counts = record.matchTypeCounts.entries
        .where((e) => e.value > 0)
        .map((e) => '${e.key.displayName} ${e.value}')
        .join('　');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatDate(record.date),
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'シャトル '),
                    TextSpan(
                      text: '${record.totalShuttles}',
                      style: TextStyle(
                        fontFamily: AppFonts.of(context).number,
                        fontSize: 20,
                      ),
                    ),
                    const TextSpan(text: ' 個'),
                  ]),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.text),
                ),
                if (counts.isNotEmpty)
                  Text(counts,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          IconButton(
            tooltip: '削除',
            icon: const Icon(Icons.delete_outline, color: AppColors.muted),
            onPressed: () => _delete(record),
          ),
        ],
      ),
    );
  }
}
