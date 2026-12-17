part of 'player_list_screen.dart';

/// 参加表のスクリーンショットから参加メンバーを設定する。
extension _PlayerImageAttendance on _PlayerListScreenState {
  Future<void> _startImageAttendance(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await FilePicker.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final bytes = picked?.files.firstOrNull?.bytes;
    if (bytes == null || !context.mounted) return;

    final navigator = Navigator.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Text('名前を読み取っています。\n初めてのときは準備に少し時間がかかります'),
              ),
            ],
          ),
        ),
      ),
    );
    AttendanceMatchResult? result;
    try {
      final passes = await const TextRecognition().recognize(bytes);
      result = const AttendanceImageMatcher().match(
        passes,
        _playerNotifier.players,
        ignoredNames: appSettings.value.ignoredAttendanceNames,
      );
    } catch (error) {
      debugPrint('Failed to read attendance image: $error');
    } finally {
      navigator.pop();
    }
    if (!context.mounted) return;
    if (result == null) {
      messenger.showSnackBar(
          const SnackBar(content: Text('画像を読み取れませんでした。通信できる状態でもう一度試してください')));
      return;
    }
    if (result.matches.isEmpty && result.unmatchedNames.isEmpty) {
      messenger
          .showSnackBar(const SnackBar(content: Text('画像から名前が見つかりませんでした')));
      return;
    }

    final decision = await showImageAttendanceDialog(
        context, result, _playerNotifier.players);
    if (decision == null) return;
    if (decision.notNames.isNotEmpty) {
      final settings = appSettings.value;
      await appSettings.update(settings.copyWith(
          ignoredAttendanceNames: {
        ...settings.ignoredAttendanceNames,
        for (final name in decision.notNames)
          AttendanceImageMatcher.normalize(name),
      }.toList()));
    }
    if (decision.newPlayers.isNotEmpty) {
      try {
        await _playerNotifier.addPlayersBulk(decision.newPlayers);
      } on DuplicatePlayerNameException {
        messenger.showSnackBar(const SnackBar(
            content: Text(DuplicatePlayerNameException.message)));
        return;
      }
    }
    final count = await _playerNotifier.applyImageAttendance(
      attendingIds: decision.attendingIds,
      deactivateOthers: decision.deactivateOthers,
      newAliases: decision.newAliases,
    );
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$count人を参加にしました')));
  }
}
