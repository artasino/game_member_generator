import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
import '../../domain/entities/player.dart';
import '../di/app_scope.dart';
import '../services/app_backup_service.dart';
import '../services/text_file_exchange.dart';
import '../theme/app_colors.dart';

/// 「その他」に置く、データのバックアップと復元。
class BackupTiles extends StatefulWidget {
  const BackupTiles({super.key, this.files = const TextFileExchange()});

  final TextFileExchange files;

  @override
  State<BackupTiles> createState() => _BackupTilesState();
}

class _BackupTilesState extends State<BackupTiles> {
  bool _busy = false;

  AppBackupService get _service =>
      AppBackupService(AppScope.of(context).repositories);

  Future<void> _export() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final backup = await _service.collect();
      final saved = await widget.files.save(
        content: backup.encode(),
        fileName: backupFileName(backup.createdAt),
        extension: 'json',
        mimeType: 'application/json',
      );
      if (saved) {
        messenger.showSnackBar(
          const SnackBar(content: Text('バックアップを書き出しました')),
        );
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('バックアップを書き出せませんでした')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final file = await widget.files.pick(const ['json']);
      if (file == null || !mounted) return;
      final AppBackup backup;
      try {
        backup = AppBackup.decode(file.content);
      } on BackupFormatException catch (error) {
        await _showMessage('復元できません', error.message);
        return;
      }
      if (!mounted || await _confirmRestore(backup) != true) return;
      final List<Player> skipped;
      try {
        skipped = await _service.restore(backup);
      } catch (_) {
        await _showMessage('復元できませんでした', '途中で失敗したため、復元する前のデータに戻しました。');
        return;
      }
      if (!mounted) return;
      final skippedNote = skipped.isEmpty
          ? ''
          : '\n\n同じ名前のメンバーが重なっていたため、先にあった方だけを入れました。'
              '入れなかったメンバー：'
              '${skipped.map((p) => '${p.name}（${p.gender == Gender.male ? '男性' : '女性'}）').join('、')}';
      await _showMessage('復元しました', 'バックアップの内容を読み込み直します。$skippedNote');
      if (mounted) AppScope.reload(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirmRestore(AppBackup backup) {
    final d = backup.createdAt;
    final created =
        '${d.year}/${d.month}/${d.day} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
    final games = backup.sessions.length;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('バックアップから復元'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$created に作ったバックアップです。'),
            const SizedBox(height: 8),
            Text('メンバー ${backup.players.length}人・試合 $games試合・'
                '出費 ${backup.expense?.entries.length ?? 0}件・'
                'シャトル在庫 ${backup.shuttleStocks.length}件・'
                '消費記録 ${backup.shuttleUsageRecords.length}件'),
            const SizedBox(height: 12),
            const Text(
              '今のメンバー・試合履歴・費用などは、すべてこの内容に置き換わります。',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('置き換えて復元',
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
  }

  Future<void> _showMessage(String title, String message) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          enabled: !_busy,
          title: const Text('バックアップを書き出す'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: _export,
        ),
        const Divider(height: 0),
        ListTile(
          enabled: !_busy,
          title: const Text('バックアップから復元'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: _restore,
        ),
      ],
    );
  }
}

/// 例: game_member_backup_20261209_1830.json
String backupFileName(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'game_member_backup_${d.year}${two(d.month)}${two(d.day)}'
      '_${two(d.hour)}${two(d.minute)}.json';
}
