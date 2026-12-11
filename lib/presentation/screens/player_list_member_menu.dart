part of 'player_list_screen.dart';

/// メンバーの長押しメニューと、当日の参加・遅刻・削除の操作。
extension _PlayerMemberMenu on _PlayerListScreenState {
  void _showPlayerQuickMenu(BuildContext context, Player player) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // どの人のメニューかを、名前（男女の色）で示す。
                Container(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    player.name,
                    style: TextStyle(
                      fontFamily: AppFonts.of(context).name,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: GenderTheme.getColor(player.gender),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('メンバー情報を編集'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showAddEditDialog(context, player: player);
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.coffee_outlined),
                  title: const Text('一時休み'),
                  subtitle: const Text('次の1試合だけ休む'),
                  value: player.isMustRest,
                  onChanged: (v) async {
                    Navigator.pop(sheetContext);
                    await _playerNotifier.updatePlayer(player.copyWith(
                      isMustRest: v,
                      isEarlyDeparture: v ? false : player.isEarlyDeparture,
                    ));
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.exit_to_app),
                  title: const Text('早退'),
                  subtitle: const Text('これ以降の試合に出ない'),
                  value: player.isEarlyDeparture,
                  onChanged: (v) async {
                    Navigator.pop(sheetContext);
                    await _playerNotifier.updatePlayer(player.copyWith(
                      isEarlyDeparture: v,
                      isMustRest: v ? false : player.isMustRest,
                    ));
                  },
                ),
                if (player.isActive)
                  ListTile(
                    leading: const Icon(Icons.schedule),
                    title: const Text('遅刻'),
                    subtitle: player.lateArrivalRound == null
                        ? const Text('何試合目から参加するか設定')
                        : Text('第${player.lateArrivalRound}試合から参加'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _showLateArrivalDialog(context, player);
                    },
                  ),
                ListTile(
                  leading: Icon(
                      player.isActive ? Icons.person_remove : Icons.person_add),
                  title: Text(player.isActive ? '今日の参加から外す' : '本日の参加に追加'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    if (player.isActive) {
                      _removeFromToday(player);
                    } else {
                      _showActivateDeactivateDialog(context, player);
                    }
                  },
                ),
                // ペアの設定は、編集画面を開かずにここから選んで、すぐ保存する。
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.link_off),
                  title: const Text('同時出場制限'),
                  subtitle: Text(_partnerName(player.excludedPartnerId)),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickPartnerFromMenu(player, null);
                  },
                ),
                for (final mixed in [false, true])
                  ListTile(
                    leading: const Icon(Icons.group_outlined),
                    title: Text(mixed ? '混合の固定ペア' : '同性の固定ペア'),
                    subtitle: Text(_partnerName(mixed
                        ? player.mixedPartnerId
                        : player.sameGenderPartnerId)),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _pickPartnerFromMenu(player, mixed);
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showLateArrivalDialog(
      BuildContext context, Player player) async {
    final sessions = _sessionNotifier.sessions;
    final result = await showDialog<({int? round})>(
      context: context,
      builder: (_) => _LateArrivalDialog(
        player: player,
        // 次に作る試合の番号。
        nextRound: sessions.isEmpty ? 1 : sessions.last.index + 1,
        validate: (round) => _validateArrivalRound(player, round),
      ),
    );
    if (!mounted || result == null) return;
    await _playerNotifier.updatePlayer(
      player.copyWith(lateArrivalRound: result.round),
    );
  }

  String? _validateArrivalRound(Player? player, int? arrivalRound) {
    if (arrivalRound == null || arrivalRound < 1) {
      return '1以上の試合番号を入力してください。';
    }
    if (player == null || arrivalRound == player.lateArrivalRound) return null;
    for (final session in _sessionNotifier.sessions) {
      if (session.index >= arrivalRound) break;
      if (session.games.any((game) => [
            game.teamA.player1.id,
            game.teamA.player2.id,
            game.teamB.player1.id,
            game.teamB.player2.id,
          ].contains(player.id))) {
        return '第${session.index}試合に出場済みです。';
      }
    }
    return null;
  }

  Future<void> _removeFromToday(Player player) async {
    final changed = await _playerNotifier.setActiveBulk([player.id], false);
    if (!mounted || changed == 0) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${player.name}さんを今日の参加から外しました'),
        // ボタン付きの通知は、指定しないと閉じるまで残り続ける。
        persist: false,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: '元に戻す',
          onPressed: () => _playerNotifier.setActiveBulk([player.id], true),
        ),
      ));
  }

  Future<bool?> _showDeleteConfirm(BuildContext context, Player player) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('メンバー登録を削除'),
        content: Text('${player.name}さんのメンバー登録を削除しますか？'),
        actions: [
          AppActionButton(
            label: 'キャンセル',
            onPressed: () => Navigator.pop(dialogContext, false),
            isPrimary: false,
          ),
          AppActionButton(
            label: '削除',
            onPressed: () => Navigator.pop(dialogContext, true),
            isPrimary: true,
            color: Theme.of(dialogContext).colorScheme.error,
          ),
        ],
      ),
    );
  }

  String _partnerName(String? id) =>
      id == null ? '未設定' : _playerNotifier.getPlayerNameById(id) ?? '未設定';

  /// 長押しメニューからペアの相手を選び、その場で保存する。
  /// [fixedMixed] が null なら同時出場制限、true なら混合、false なら同性の固定ペア。
  void _pickPartnerFromMenu(Player player, bool? fixedMixed) {
    final current = switch (fixedMixed) {
      null => player.excludedPartnerId,
      true => player.mixedPartnerId,
      false => player.sameGenderPartnerId,
    };
    _showPartnerSelector(
      context,
      player.id,
      player.name,
      player.gender,
      current,
      (id) async {
        if (id == current) return;
        try {
          if (fixedMixed == null) {
            if (id == null) {
              await _playerNotifier.unlinkPartner(player.id);
            } else {
              await _playerNotifier.linkPartner(player.id, id);
            }
          } else {
            final latest = _playerNotifier.players
                    .where((p) => p.id == player.id)
                    .firstOrNull ??
                player;
            await _playerNotifier.savePlayerWithFixedPairs(
              fixedMixed
                  ? latest.copyWith(mixedPartnerId: id)
                  : latest.copyWith(sameGenderPartnerId: id),
              isNew: false,
            );
          }
        } on FixedPartnerUnavailableException {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('固定ペアを設定できません。相手を選び直してください。')));
          return;
        }
        if (!mounted) return;
        final kind = switch (fixedMixed) {
          null => '同時出場制限',
          true => '混合の固定ペア',
          false => '同性の固定ペア',
        };
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
              content: Text(id == null
                  ? '${player.name}さんの$kindを解除しました'
                  : '${player.name}さんの$kindを${_partnerName(id)}さんにしました')));
      },
      fixedMixed: fixedMixed,
    );
  }

  void _showActivateDeactivateDialog(BuildContext context, Player player) {
    final isToActivate = !player.isActive;
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("参加メンバー設定",
              style: TextStyle(fontWeight: FontWeight.w900)),
          content:
              Text(isToActivate ? '今日の参加メンバーに登録しますか？' : '今日の参加メンバーから外しますか？'),
          actions: [
            AppActionButton(
              label: 'キャンセル',
              onPressed: () => Navigator.pop(context),
              isPrimary: false,
            ),
            AppActionButton(
              label: 'OK',
              onPressed: () async {
                if (isToActivate) {
                  await _playerNotifier.setActiveBulk([player.id], true);
                  if (context.mounted) Navigator.pop(context);
                } else {
                  Navigator.pop(context);
                  await _removeFromToday(player);
                }
              },
              isPrimary: true,
            ),
          ],
        );
      },
    );
  }
}

/// 遅刻の参加開始を設定するダイアログ。「次の試合から」「その次から」を選ぶか、
/// 試合番号を直接入力する。
class _LateArrivalDialog extends StatefulWidget {
  final Player player;
  final int nextRound;
  final String? Function(int? round) validate;

  const _LateArrivalDialog({
    required this.player,
    required this.nextRound,
    required this.validate,
  });

  @override
  State<_LateArrivalDialog> createState() => _LateArrivalDialogState();
}

class _LateArrivalDialogState extends State<_LateArrivalDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(
    text: (widget.player.lateArrivalRound ?? widget.nextRound).toString(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final presets = [
      (label: '次の試合から', round: widget.nextRound),
      (label: 'その次から', round: widget.nextRound + 1),
    ];
    return AlertDialog(
      title: Text('${widget.player.name}さんの遅刻設定'),
      scrollable: true,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in presets)
                    ChoiceChip(
                      label: Text('${preset.label}（第${preset.round}試合）'),
                      selected: _controller.text.trim() == '${preset.round}',
                      onSelected: (_) {
                        _controller.text = '${preset.round}';
                        _formKey.currentState?.validate();
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _controller,
              decoration: const InputDecoration(
                labelText: '何試合目から参加',
                helperText: '番号を直接入力することもできます',
              ),
              keyboardType: TextInputType.number,
              validator: (value) =>
                  widget.validate(int.tryParse(value?.trim() ?? '')),
            ),
          ],
        ),
      ),
      actions: [
        AppActionButton(
          label: 'キャンセル',
          onPressed: () => Navigator.pop(context),
          isPrimary: false,
        ),
        if (widget.player.lateArrivalRound != null)
          AppActionButton(
            label: '遅刻を解除',
            onPressed: () => Navigator.pop(context, (round: null)),
            isPrimary: false,
          ),
        AppActionButton(
          label: '保存',
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(
                  context, (round: int.parse(_controller.text.trim())));
            }
          },
          isPrimary: true,
        ),
      ],
    );
  }
}
