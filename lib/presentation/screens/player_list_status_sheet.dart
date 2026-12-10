part of 'player_list_screen.dart';

/// 今日の参加メンバーのうち、遅刻・早退・一時休みの人をまとめて確認する。
extension _PlayerStatusSheet on _PlayerListScreenState {
  /// 今日の参加メンバーで、遅刻・早退・一時休みのいずれかが付いている人。
  List<Player> _playersWithTodayStatus() => _playerNotifier.players
      .where((p) =>
          p.isActive &&
          (p.lateArrivalRound != null || p.isEarlyDeparture || p.isMustRest))
      .toList();

  /// 見出しの横に置く、今日の参加状態を開くボタン。該当者がいるときだけ、
  /// 人数を文字で出す。
  Widget? _buildTodayStatusButton() {
    final count = _playersWithTodayStatus().length;
    if (count == 0) return null;
    return Tooltip(
      message: '今日の参加状態',
      child: TextButton(
        onPressed: () => _showTodayStatusSheet(context),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(0, 24),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        child: Text('遅刻など $count人'),
      ),
    );
  }

  void _showTodayStatusSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: _playerNotifier,
        builder: (sheetContext, _) {
          final active = _playerNotifier.players.where((p) => p.isActive);
          final late = active.where((p) => p.lateArrivalRound != null).toList()
            ..sort(
                (a, b) => a.lateArrivalRound!.compareTo(b.lateArrivalRound!));
          final early = active.where((p) => p.isEarlyDeparture).toList();
          final rest =
              active.where((p) => p.isMustRest && !p.isEarlyDeparture).toList();

          Widget section(
            String title,
            IconData icon,
            Color color,
            List<Player> players,
            String Function(Player) detail,
          ) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      Icon(icon, size: 18, color: color),
                      const SizedBox(width: 8),
                      Text(
                        '$title ${players.length}人',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                if (players.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(42, 0, 16, 4),
                    child: Text('いません',
                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  ),
                for (final p in players)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 42, right: 8),
                    title: Text(p.name,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                    subtitle: Text(detail(p)),
                    trailing: const Icon(Icons.more_horiz),
                    // 対象者の既存のメニューから設定を直せる。
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _showPlayerQuickMenu(context, p);
                    },
                  ),
              ],
            );
          }

          final total = active.length;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      '今日の参加状態（参加 $total人）',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  section('遅刻', Icons.schedule, AppColors.primary, late,
                      (p) => '第${p.lateArrivalRound}試合から参加'),
                  section('一時休み', Icons.coffee_outlined, AppColors.oneRoundRest,
                      rest, (_) => '次の1試合を休む'),
                  section('早退', Icons.exit_to_app, AppColors.danger, early,
                      (_) => 'これ以降の試合を休む'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
