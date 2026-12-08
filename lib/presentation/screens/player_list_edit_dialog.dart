part of 'player_list_screen.dart';

/// メンバーの追加・編集ダイアログと、固定ペア・同時出場制限の相手選び。
extension _PlayerEditDialog on _PlayerListScreenState {
  void _showAddEditDialog(BuildContext context, {Player? player}) {
    final isEdit = player != null;
    final nameController = TextEditingController(text: player?.name ?? '');
    final yomiganaController =
        TextEditingController(text: player?.yomigana ?? '');
    Gender selectedGender = player?.gender ?? Gender.male;
    bool isMustRest = player?.isMustRest ?? false;
    bool isEarlyDeparture = player?.isEarlyDeparture ?? false;
    String? currentExcludedPartnerId = player?.excludedPartnerId;
    String? sameGenderPartnerId = player?.sameGenderPartnerId;
    String? mixedPartnerId = player?.mixedPartnerId;
    String? fixedPartnerError;
    String? nameError;
    bool isLate = player?.lateArrivalRound != null;
    var arrivalText = player?.lateArrivalRound?.toString() ?? '';
    String? arrivalError;
    bool saving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(isEdit ? 'メンバー編集' : 'メンバー登録',
                  style: const TextStyle(fontWeight: FontWeight.w900)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      autofocus: !isEdit,
                      onChanged: (_) {
                        if (nameError != null) setState(() => nameError = null);
                      },
                      decoration: InputDecoration(
                        labelText: '名前',
                        errorText: nameError,
                        errorMaxLines: 3,
                        hintText: '例: 山田 太郎',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: yomiganaController,
                      decoration: InputDecoration(
                        labelText: 'よみがな',
                        hintText: '例: やまだ たろう',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('性別',
                          style: TextStyle(fontWeight: FontWeight.bold)),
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
                        selected: <Gender>{selectedGender},
                        onSelectionChanged: (Set<Gender> newSelection) {
                          setState(() {
                            if (selectedGender != newSelection.first) {
                              sameGenderPartnerId = null;
                              mixedPartnerId = null;
                              fixedPartnerError = null;
                            }
                            selectedGender = newSelection.first;
                            nameError = null;
                          });
                        },
                      ),
                    ),
                    const Divider(height: 32),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('同時出場制限',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        currentExcludedPartnerId != null
                            ? Icons.link
                            : Icons.link_off,
                        color: currentExcludedPartnerId != null
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outline,
                      ),
                      title: Text(
                        currentExcludedPartnerId != null
                            ? 'ペア: ${_playerNotifier.getPlayerNameById(currentExcludedPartnerId!)}'
                            : 'ペア相手を設定していません',
                        style: const TextStyle(fontSize: 14),
                      ),
                      subtitle: const Text('子連れ夫婦など、同時出場させない相手を選択',
                          style: TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        _showPartnerSelector(
                          context,
                          player?.id,
                          nameController.text.isEmpty
                              ? '新規メンバー'
                              : nameController.text,
                          selectedGender,
                          currentExcludedPartnerId,
                          (newId) {
                            setState(() => currentExcludedPartnerId = newId);
                          },
                        );
                      },
                    ),
                    for (final mixed in [false, true])
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.group_outlined),
                        title: Text(mixed ? '混合の固定ペア' : '同性の固定ペア'),
                        subtitle: Text(_playerNotifier.getPlayerNameById(
                              (mixed ? mixedPartnerId : sameGenderPartnerId) ??
                                  '',
                            ) ??
                            '未設定'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showPartnerSelector(
                          context,
                          player?.id,
                          nameController.text,
                          selectedGender,
                          mixed ? mixedPartnerId : sameGenderPartnerId,
                          (id) => setState(() {
                            if (mixed) {
                              mixedPartnerId = id;
                            } else {
                              sameGenderPartnerId = id;
                            }
                            fixedPartnerError = null;
                          }),
                          fixedMixed: mixed,
                        ),
                      ),
                    if (fixedPartnerError != null)
                      Text(fixedPartnerError!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    const Divider(height: 32),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('遅刻'),
                      value: isLate,
                      onChanged: (value) => setState(() {
                        isLate = value;
                        arrivalError = null;
                      }),
                    ),
                    if (isLate)
                      TextFormField(
                        initialValue: arrivalText,
                        decoration: InputDecoration(
                          labelText: '何試合目から参加',
                          errorText: arrivalError,
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (value) {
                          arrivalText = value;
                          if (arrivalError != null) {
                            setState(() => arrivalError = null);
                          }
                        },
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('一時休み',
                                style: TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.bold)),
                            value: isMustRest,
                            onChanged: (v) {
                              setState(() {
                                isMustRest = v;
                                if (v) isEarlyDeparture = false;
                              });
                            },
                            activeThumbColor:
                                Theme.of(context).colorScheme.tertiary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('早退',
                                style: TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.bold)),
                            value: isEarlyDeparture,
                            onChanged: (v) {
                              setState(() {
                                isEarlyDeparture = v;
                                if (v) isMustRest = false;
                              });
                            },
                            activeThumbColor:
                                Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ),
                    if (player != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('メンバー登録を削除'),
                          style: TextButton.styleFrom(
                            foregroundColor:
                                Theme.of(context).colorScheme.error,
                          ),
                          onPressed: () async {
                            if (saving) return;
                            saving = true;
                            try {
                              final confirmed =
                                  await _showDeleteConfirm(context, player);
                              if (confirmed != true || !context.mounted) return;
                              await _playerNotifier.removePlayer(player.id);
                              if (context.mounted) Navigator.pop(context);
                            } finally {
                              saving = false;
                            }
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
                  label: isEdit ? '更新' : '登録',
                  onPressed: () async {
                    if (saving) return;
                    final name = nameController.text.trim();
                    final yomigana = yomiganaController.text.trim();
                    if (name.isEmpty || yomigana.isEmpty) return;

                    final arrivalRound =
                        isLate ? int.tryParse(arrivalText.trim()) : null;
                    final validationError = isLate
                        ? _validateArrivalRound(player, arrivalRound)
                        : null;
                    if (validationError != null) {
                      setState(() => arrivalError = validationError);
                      return;
                    }

                    saving = true;
                    try {
                      final finalPlayerId = player?.id ??
                          DateTime.now().millisecondsSinceEpoch.toString();
                      final updatedPlayer = (player ??
                              Player(
                                id: finalPlayerId,
                                name: name,
                                yomigana: yomigana,
                                gender: selectedGender,
                              ))
                          .copyWith(
                        name: name,
                        yomigana: yomigana,
                        gender: selectedGender,
                        isMustRest: isMustRest,
                        isEarlyDeparture: isEarlyDeparture,
                        lateArrivalRound: arrivalRound,
                        sameGenderPartnerId: sameGenderPartnerId,
                        mixedPartnerId: mixedPartnerId,
                      );
                      await _playerNotifier.savePlayerWithFixedPairs(
                        updatedPlayer,
                        isNew: !isEdit,
                      );

                      final originalPartnerId = player?.excludedPartnerId;
                      if (currentExcludedPartnerId != originalPartnerId) {
                        if (currentExcludedPartnerId == null) {
                          await _playerNotifier.unlinkPartner(finalPlayerId);
                        } else {
                          await _playerNotifier.linkPartner(
                              finalPlayerId, currentExcludedPartnerId!);
                        }
                      }
                    } on FixedPartnerUnavailableException {
                      if (context.mounted) {
                        setState(() =>
                            fixedPartnerError = '固定ペアを設定できません。相手を選び直してください。');
                      }
                      return;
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

                    if (context.mounted) Navigator.pop(context);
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

  void _showPartnerSelector(
    BuildContext context,
    String? currentPlayerId,
    String currentPlayerName,
    Gender currentGender,
    String? currentPartnerId,
    ValueChanged<String?> onSelected, {
    bool? fixedMixed,
  }) {
    final allPlayers = _playerNotifier.players;
    final TextEditingController selectorSearchController =
        TextEditingController();
    String selectorQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.sheetTop)),
      ),
      builder: (context) {
        return StatefulBuilder(builder: (context, setSheetState) {
          return DraggableScrollableSheet(
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder: (context, scrollController) {
              final candidates = allPlayers.where((p) {
                if (currentPlayerId != null && p.id == currentPlayerId) {
                  return false;
                }
                if (fixedMixed != null &&
                    (p.gender != currentGender) != fixedMixed) {
                  return false;
                }
                final linkedId = switch (fixedMixed) {
                  true => p.mixedPartnerId,
                  false => p.sameGenderPartnerId,
                  null => p.excludedPartnerId,
                };
                if (linkedId != null && linkedId != currentPlayerId) {
                  return false;
                }

                if (selectorQuery.isNotEmpty) {
                  return p.name.contains(selectorQuery) ||
                      p.yomigana.contains(selectorQuery);
                }
                return true;
              }).toList()
                ..sort((a, b) {
                  if (a.gender != b.gender) {
                    return a.gender != currentGender ? -1 : 1;
                  }
                  return a.yomigana.compareTo(b.yomigana);
                });

              return Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      children: [
                        Text(
                          switch (fixedMixed) {
                            true => '混合の固定ペアを選ぶ',
                            false => '同性の固定ペアを選ぶ',
                            null => '同時出場制限ペアの設定',
                          },
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: selectorSearchController,
                          decoration: InputDecoration(
                            hintText: 'ペア候補を検索...',
                            prefixIcon: const Icon(Icons.search),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg),
                          ),
                          onChanged: (v) {
                            setSheetState(() => selectorQuery = v.trim());
                          },
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (currentPartnerId != null && selectorQuery.isEmpty) ...[
                    ListTile(
                      leading: Icon(Icons.link_off,
                          color: Theme.of(context).colorScheme.error),
                      title: Text('現在のペア設定を解除する',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                      onTap: () {
                        onSelected(null);
                        Navigator.pop(context);
                      },
                    ),
                    const Divider(height: 1),
                  ],
                  Expanded(
                    child: candidates.isEmpty
                        ? Center(
                            child: Text('候補者が見つかりません',
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.outline)))
                        : ListView.builder(
                            controller: scrollController,
                            itemCount: candidates.length,
                            itemBuilder: (context, index) {
                              final candidate = candidates[index];
                              final isCurrentPartner =
                                  currentPartnerId == candidate.id;

                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      candidate.gender == Gender.male
                                          ? Theme.of(context)
                                              .colorScheme
                                              .primary
                                              .withValues(alpha: 0.1)
                                          : Theme.of(context)
                                              .colorScheme
                                              .secondary
                                              .withValues(alpha: 0.1),
                                  child: Icon(
                                    candidate.gender == Gender.male
                                        ? Icons.male
                                        : Icons.female,
                                    size: 16,
                                    color: candidate.gender == Gender.male
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                            .colorScheme
                                            .secondary,
                                  ),
                                ),
                                title: Text(candidate.name),
                                subtitle: Text(
                                  candidate.yomigana,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                trailing: isCurrentPartner
                                    ? Icon(Icons.check_circle,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary)
                                    : null,
                                onTap: () {
                                  onSelected(candidate.id);
                                  Navigator.pop(context);
                                },
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          );
        });
      },
    );
  }
}
