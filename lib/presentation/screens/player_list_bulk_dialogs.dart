part of 'player_list_screen.dart';

/// まとめて追加・削除・参加変更のダイアログ。
extension _PlayerBulkDialogs on _PlayerListScreenState {
  void _showBulkAddDialog(BuildContext context) {
    final rows = List<_BulkAddRowInput>.generate(3, (_) => _BulkAddRowInput());
    bool isMustRest = false;
    bool saving = false;
    String? nameError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('複数メンバーを登録',
                      style: TextStyle(fontWeight: FontWeight.w900)),
                  if (nameError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        nameError!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.error,
                            ),
                      ),
                    ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('登録したいメンバーを入力してください'),
                    const SizedBox(height: 12),
                    ...rows.asMap().entries.map((entry) {
                      final index = entry.key;
                      final row = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.md - 2),
                          decoration: BoxDecoration(
                            border: Border.all(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Text('メンバー ${index + 1}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  const Spacer(),
                                  if (rows.length > 1)
                                    IconButton(
                                      icon: Icon(Icons.close,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error),
                                      onPressed: () {
                                        setState(() {
                                          rows.removeAt(index).dispose();
                                        });
                                      },
                                      tooltip: 'この行を削除',
                                    ),
                                ],
                              ),
                              TextField(
                                controller: row.nameController,
                                decoration: InputDecoration(
                                  labelText: '名前',
                                  hintText: '例: 山田 太郎',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: row.yomiganaController,
                                decoration: InputDecoration(
                                  labelText: 'よみがな',
                                  hintText: '例: やまだ たろう',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: SegmentedButton<Gender>(
                                  segments: const <ButtonSegment<Gender>>[
                                    ButtonSegment<Gender>(
                                      value: Gender.male,
                                      icon: Icon(Icons.male),
                                      tooltip: '男性',
                                    ),
                                    ButtonSegment<Gender>(
                                      value: Gender.female,
                                      icon: Icon(Icons.female),
                                      tooltip: '女性',
                                    ),
                                  ],
                                  selected: <Gender>{row.selectedGender},
                                  onSelectionChanged:
                                      (Set<Gender> newSelection) {
                                    setState(() {
                                      row.selectedGender = newSelection.first;
                                      nameError = null;
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() => rows.add(_BulkAddRowInput()));
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('入力行を追加'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('次の試合は必ず休み',
                          style: TextStyle(fontSize: 14)),
                      value: isMustRest,
                      onChanged: (v) => setState(() => isMustRest = v),
                      activeThumbColor: Theme.of(context).colorScheme.tertiary,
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
                AppActionButton(
                  label: '登録',
                  onPressed: () async {
                    if (saving) return;
                    final players = <Player>[];
                    for (final row in rows) {
                      final name = row.nameController.text.trim();
                      final yomigana = row.yomiganaController.text.trim();
                      if (name.isEmpty || yomigana.isEmpty) continue;
                      players.add(Player(
                        id: '${DateTime.now().microsecondsSinceEpoch}_${players.length}',
                        name: name,
                        yomigana: yomigana,
                        gender: row.selectedGender,
                        isMustRest: isMustRest,
                      ));
                    }

                    if (players.isEmpty) return;
                    saving = true;
                    final (int, int) result;
                    try {
                      result = await _playerNotifier.addPlayersBulk(players);
                    } on DuplicatePlayerNameException {
                      if (context.mounted) {
                        setState(() {
                          nameError = DuplicatePlayerNameException.message;
                        });
                      }
                      return;
                    } finally {
                      saving = false;
                    }
                    if (!context.mounted) return;
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content:
                            Text('${result.$1}名を登録しました（重複スキップ: ${result.$2}名）'),
                      ),
                    );
                  },
                  isPrimary: true,
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(() {
      for (final row in rows) {
        row.dispose();
      }
    });
  }

  void _showAddMemberTypeSelector(BuildContext parentContext) {
    showDialog(
      context: parentContext,
      builder: (context) {
        return AlertDialog(
          title: const Text('登録方法を選択',
              style: TextStyle(fontWeight: FontWeight.w900)),
          contentPadding: const EdgeInsets.only(top: 8),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.person_add),
                title: const Text('1人ずつ登録'),
                subtitle: const Text('個別に登録します'),
                onTap: () {
                  Navigator.pop(context);
                  _showAddEditDialog(parentContext);
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add),
                title: const Text('複数人をまとめて登録'),
                subtitle: const Text('入力フォームで一括登録します'),
                onTap: () {
                  Navigator.pop(context);
                  _showBulkAddDialog(parentContext);
                },
              ),
            ],
          ),
          actions: [
            AppActionButton(
              label: '閉じる',
              isPrimary: false,
              onPressed: () => Navigator.pop(context),
            )
          ],
        );
      },
    );
  }

  void _showBulkDeleteDialog(BuildContext context) {
    final queryController = TextEditingController();
    final selectedIds = <String>{};
    String query = '';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final candidates = _playerNotifier.players.where((p) {
              if (query.isEmpty) return true;
              return p.name.contains(query) || p.yomigana.contains(query);
            }).toList()
              ..sort((a, b) => a.yomigana.compareTo(b.yomigana));

            return AlertDialog(
              title: const Text('複数メンバーを削除',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: queryController,
                      decoration: InputDecoration(
                        hintText: '名前・よみがなで検索',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => setState(() => query = v.trim()),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '削除対象: ${selectedIds.length}名',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: candidates.isEmpty
                          ? Center(
                              child: Text('対象メンバーが見つかりません',
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outline)),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              itemCount: candidates.length,
                              itemBuilder: (context, index) {
                                final p = candidates[index];
                                final checked = selectedIds.contains(p.id);
                                final isMale = p.gender == Gender.male;
                                final genderColor =
                                    GenderTheme.getColor(p.gender);

                                return CheckboxListTile(
                                  dense: true,
                                  value: checked,
                                  title: Row(
                                    children: [
                                      Text(p.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: genderColor.withValues(
                                              alpha: 0.1),
                                          borderRadius: BorderRadius.circular(
                                              AppRadius.tag),
                                          border: Border.all(
                                              color: genderColor.withValues(
                                                  alpha: 0.5)),
                                        ),
                                        child: Text(
                                          isMale ? '男' : '女',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: genderColor,
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(p.yomigana),
                                  activeColor: genderColor,
                                  onChanged: (v) {
                                    setState(() {
                                      if (v == true) {
                                        selectedIds.add(p.id);
                                      } else {
                                        selectedIds.remove(p.id);
                                      }
                                    });
                                  },
                                );
                              },
                            ),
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
                AppActionButton(
                  label: '削除',
                  color: Theme.of(context).colorScheme.error,
                  isPrimary: false,
                  onPressed: selectedIds.isEmpty
                      ? null
                      : () async {
                          final removed = await _playerNotifier
                              .removePlayersBulk(selectedIds.toList());
                          if (!context.mounted) return;
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('$removed名を削除しました')),
                          );
                        },
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showBulkParticipationDialog(BuildContext context,
      {required bool isToActivate}) {
    final queryController = TextEditingController();
    final selectedIds = <String>{};
    String query = '';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final candidates = _playerNotifier.players.where((p) {
              if (p.isActive == isToActivate) return false;
              if (query.isEmpty) return true;
              return p.name.contains(query) || p.yomigana.contains(query);
            }).toList()
              ..sort((a, b) => a.yomigana.compareTo(b.yomigana));

            return AlertDialog(
              title: Text(isToActivate ? '参加メンバーに複数登録' : '参加メンバーを複数解除',
                  style: const TextStyle(fontWeight: FontWeight.w900)),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: queryController,
                      decoration: InputDecoration(
                        hintText: '名前・よみがなで検索',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => setState(() => query = v.trim()),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${isToActivate ? '登録対象' : '解除対象'}: ${selectedIds.length}名',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: candidates.isEmpty
                          ? Center(
                              child: Text(
                                isToActivate
                                    ? '登録可能なメンバーがいません'
                                    : '解除可能なメンバーがいません',
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.outline),
                              ),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              itemCount: candidates.length,
                              itemBuilder: (context, index) {
                                final p = candidates[index];
                                final checked = selectedIds.contains(p.id);
                                final isMale = p.gender == Gender.male;
                                final genderColor =
                                    GenderTheme.getColor(p.gender);

                                return CheckboxListTile(
                                  dense: true,
                                  value: checked,
                                  title: Row(
                                    children: [
                                      Text(p.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: genderColor.withValues(
                                              alpha: 0.1),
                                          borderRadius: BorderRadius.circular(
                                              AppRadius.tag),
                                          border: Border.all(
                                              color: genderColor.withValues(
                                                  alpha: 0.5)),
                                        ),
                                        child: Text(
                                          isMale ? '男' : '女',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: genderColor,
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(p.yomigana),
                                  activeColor: genderColor,
                                  onChanged: (v) {
                                    setState(() {
                                      if (v == true) {
                                        selectedIds.add(p.id);
                                      } else {
                                        selectedIds.remove(p.id);
                                      }
                                    });
                                  },
                                );
                              },
                            ),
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
                AppActionButton(
                  label: isToActivate ? '登録' : '解除',
                  onPressed: selectedIds.isEmpty
                      ? null
                      : () async {
                          final updated = await _playerNotifier.setActiveBulk(
                              selectedIds.toList(), isToActivate);
                          if (!context.mounted) return;
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(isToActivate
                                  ? '$updated名を参加メンバーに登録しました'
                                  : '$updated名を参加メンバーから解除しました'),
                            ),
                          );
                        },
                  isPrimary: true,
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showBulkParticipationTypeSelector(BuildContext parentContext) {
    showDialog(
      context: parentContext,
      builder: (context) {
        return AlertDialog(
          title: const Text('参加メンバーを一括設定',
              style: TextStyle(fontWeight: FontWeight.w900)),
          contentPadding: const EdgeInsets.only(top: 8),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.group_add),
                title: const Text('複数登録'),
                subtitle: const Text('選択したメンバーを参加にします'),
                onTap: () {
                  Navigator.pop(context);
                  _showBulkParticipationDialog(parentContext,
                      isToActivate: true);
                },
              ),
              ListTile(
                leading: const Icon(Icons.group_remove),
                title: const Text('複数解除'),
                subtitle: const Text('選択したメンバーを不参加にします'),
                onTap: () {
                  Navigator.pop(context);
                  _showBulkParticipationDialog(parentContext,
                      isToActivate: false);
                },
              ),
            ],
          ),
          actions: [
            AppActionButton(
              label: '閉じる',
              isPrimary: false,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        );
      },
    );
  }
}

class _BulkAddRowInput {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController yomiganaController = TextEditingController();
  Gender selectedGender = Gender.male;

  void dispose() {
    nameController.dispose();
    yomiganaController.dispose();
  }
}
