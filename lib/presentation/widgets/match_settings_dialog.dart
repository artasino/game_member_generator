part of 'match_history_widgets.dart';

class MatchSettingsDialog extends StatefulWidget {
  final SessionNotifier notifier;
  final bool isRecalc;
  final Session? currentSession;

  const MatchSettingsDialog({
    super.key,
    required this.notifier,
    required this.isRecalc,
    this.currentSession,
  });

  @override
  State<MatchSettingsDialog> createState() => _MatchSettingsDialogState();
}

class _MatchSettingsDialogState extends State<MatchSettingsDialog> {
  List<MatchType> types = [];
  List<MatchType> currentRecommendTypes = [];
  AutoMatchRecommendation? _recommendation;
  AutoMatchRecommendation? _alternativeSettings;
  final _partnerRestChoices = <String, String>{};

  List<(Player, Player)> get _availablePartnerPairs {
    final players = {
      for (final entry in _recommendationPool.active.filterAvailable().all)
        entry.id: entry.player,
    };
    return [
      for (final player in players.values)
        if (players[player.excludedPartnerId] case final partner?)
          if (partner.excludedPartnerId == player.id &&
              player.id.compareTo(partner.id) < 0)
            (player, partner),
    ];
  }

  Set<String> get _specifiedRestIds => {
        for (final (first, second) in _availablePartnerPairs)
          if (_partnerRestChoices[first.id] case final choice?)
            if (choice == first.id || choice == second.id) choice,
      };

  bool loading = true;
  bool isAutoRecommendMode = false;
  int autoCourtCount = 3;
  AutoCourtPolicy autoCourtPolicy = AutoCourtPolicy.balance;
  RequirementResult? _requirementResult;
  final _autoMatchTypeService = const AutoMatchTypeService();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await widget.notifier.getCurrentSettings();
    if (!mounted) return;

    final initialTypes = (widget.isRecalc && widget.currentSession != null)
        ? widget.currentSession!.games.map((g) => g.type).toList()
        : List<MatchType>.from(s.matchTypes);

    setState(() {
      types = initialTypes;
      if (!(widget.isRecalc && widget.currentSession != null)) {
        autoCourtCount = s.autoCourtCount;
        autoCourtPolicy = s.autoCourtPolicy;
        isAutoRecommendMode = s.isAutoRecommendMode;
        if (isAutoRecommendMode) {
          _refreshAutoRecommendedTypes();
        }
      } else {
        isAutoRecommendMode = false;
      }
      loading = false;
    });

    _updateRequirement();
  }

  PlayerStatsPool get _recommendationPool {
    final session = widget.currentSession;
    return widget.isRecalc && session != null
        ? widget.notifier.getPlayerStatsPoolForRecalculation(session.index)
        : widget.notifier.playerStatsPool;
  }

  void _updateRequirement() {
    final selectedTypes = isAutoRecommendMode ? currentRecommendTypes : types;
    final pool = _recommendationPool;
    final previous = _recommendation;
    final recommendedTypesAreCurrent = previous != null &&
        previous.matches(pool, selectedTypes) &&
        (isAutoRecommendMode ||
            setEquals(previous.forcedRestIds, _specifiedRestIds));
    final recommendation = recommendedTypesAreCurrent
        ? previous
        : isAutoRecommendMode
            ? _autoMatchTypeService.evaluate(
                pool,
                selectedTypes,
                forcedRestIds: _specifiedRestIds,
              )
            : null;
    final res = _checkRequirements(selectedTypes, recommendation);

    setState(() {
      _recommendation = recommendation;
      _requirementResult = res;
      _alternativeSettings = !isAutoRecommendMode && !res.canGenerate
          ? _autoMatchTypeService.suggestAlternative(
              pool,
              selectedTypes,
              forcedRestIds: _specifiedRestIds,
            )
          : null;
    });
  }

  void _refreshAutoRecommendedTypes() {
    _recommendation = widget.isRecalc
        ? _autoMatchTypeService.recommend(
            _recommendationPool,
            autoCourtCount,
            autoCourtPolicy,
            forcedRestIds: _specifiedRestIds,
          )
        : widget.notifier.recommendAutoCourts(
            autoCourtCount,
            autoCourtPolicy,
            specifiedRestIds: _specifiedRestIds,
          );
    currentRecommendTypes = [...?_recommendation?.matchTypes];
  }

  bool _checkRequirementWithAddType(MatchType type) {
    final selectedTypes = isAutoRecommendMode ? currentRecommendTypes : types;
    final newTypes = [...selectedTypes, type];
    final forcedRestIds = _specifiedRestIds;
    return isAutoRecommendMode || forcedRestIds.isNotEmpty
        ? _autoMatchTypeService.evaluate(
              _recommendationPool,
              newTypes,
              forcedRestIds: forcedRestIds,
            ) !=
            null
        : widget.notifier.checkRequirements(newTypes).canGenerate;
  }

  RequirementResult _checkRequirements(
    List<MatchType> matchTypes,
    AutoMatchRecommendation? recommendation,
  ) {
    if (recommendation != null) {
      return RequirementResult(
        canGenerate: true,
        predictedRestPlayerNames: recommendation.restrictedRestPlayerNames,
      );
    }
    final specifiedRestIds = _specifiedRestIds;
    if (!isAutoRecommendMode &&
        specifiedRestIds.isNotEmpty &&
        matchTypes.isNotEmpty) {
      final evaluated = _autoMatchTypeService.evaluate(
        _recommendationPool,
        matchTypes,
        forcedRestIds: specifiedRestIds,
      );
      return evaluated == null
          ? const RequirementResult(
              canGenerate: false,
              errorMessage: '休むメンバーを切り替えるか、種目を変更してください。',
            )
          : RequirementResult(
              canGenerate: true,
              predictedRestPlayerNames: evaluated.restrictedRestPlayerNames,
            );
    }
    final result = widget.notifier.checkRequirements(matchTypes);
    if (!isAutoRecommendMode || matchTypes.isEmpty) return result;
    return result.canGenerate
        ? const RequirementResult(
            canGenerate: false,
            errorMessage: '現在の出場条件で試合を作成できません。',
          )
        : result;
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const SizedBox.shrink();
    final res =
        _requirementResult ?? const RequirementResult(canGenerate: true);
    final theme = Theme.of(context);
    final selectedTypes = isAutoRecommendMode ? currentRecommendTypes : types;
    final dialogWidth = min(MediaQuery.of(context).size.width * 0.92, 560.0);

    return AlertDialog(
      title: const Text('MATCH SETTINGS',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
      content: SizedBox(
        width: dialogWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildGenderStatsHeader(),
              const SizedBox(height: 20),
              const Divider(),
              _buildModeToggle(),
              if (_availablePartnerPairs.isNotEmpty)
                _buildPartnerRestButton(res),
              const SizedBox(height: 20),
              if (isAutoRecommendMode)
                _buildAutoSettingsSection()
              else
                _buildManualSettingsSection(),
              _buildRequirementMessage(res, selectedTypes, theme),
            ],
          ),
        ),
      ),
      actions: [
        AppActionButton(
            label: 'キャンセル',
            onPressed: () => Navigator.pop(context),
            isPrimary: false),
        AppActionButton(
          label: 'スタート',
          color: AppColors.primary,
          onPressed: !res.canGenerate || selectedTypes.isEmpty
              ? null
              : () => Navigator.pop(
                    context,
                    (
                      settings: CourtSettings(
                        List.unmodifiable(selectedTypes),
                        autoCourtCount: autoCourtCount,
                        autoCourtPolicy: autoCourtPolicy,
                        isAutoRecommendMode: isAutoRecommendMode,
                      ),
                      recommendation: _recommendation,
                      specifiedRestIds: _specifiedRestIds,
                    ),
                  ),
          isPrimary: true,
        ),
      ],
    );
  }

  Widget _buildGenderStatsHeader() {
    final pool = _recommendationPool.arrived;
    final selectedTypes = isAutoRecommendMode ? currentRecommendTypes : types;

    final maleMatchCount = selectedTypes.requiredPlayerCount(isMale: true);
    final femaleMatchCount = selectedTypes.requiredPlayerCount(isMale: false);

    final recommendation = _recommendation;
    final maleCount = recommendation?.maleCount ?? pool.activeMales.length;
    final femaleCount =
        recommendation?.femaleCount ?? pool.activeFemales.length;
    final maleAvg = recommendation == null
        ? pool.activeMales.averageMatches +
            (maleCount > 0 ? maleMatchCount / maleCount : 0)
        : recommendation.projectedMaleAverage ?? 0.0;
    final femaleAvg = recommendation == null
        ? pool.activeFemales.averageMatches +
            (femaleCount > 0 ? femaleMatchCount / femaleCount : 0)
        : recommendation.projectedFemaleAverage ?? 0.0;

    return Column(
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _CompactBadge(
            icon: Icons.male,
            label: '$maleCount 名 (${maleAvg.toStringAsFixed(1)}回/人)',
            color: Colors.blue.shade700,
          ),
          const SizedBox(width: 6),
          _CompactBadge(
            icon: Icons.female,
            label: '$femaleCount 名 (${femaleAvg.toStringAsFixed(1)}回/人)',
            color: Colors.pink.shade600,
          ),
        ]),
      ],
    );
  }

  Widget _buildModeToggle() {
    return SegmentedButton<bool>(
      segments: const [
        ButtonSegment(
            value: true, label: Text('自動'), icon: Icon(Icons.auto_awesome)),
        ButtonSegment(
            value: false, label: Text('手動'), icon: Icon(Icons.touch_app))
      ],
      selected: {isAutoRecommendMode},
      onSelectionChanged: (val) => setState(() {
        isAutoRecommendMode = val.first;
        _recommendation = null;
        if (isAutoRecommendMode) {
          _refreshAutoRecommendedTypes();
        }
        _updateRequirement();
      }),
    );
  }

  Widget _buildRequirementMessage(
      RequirementResult res, List<MatchType> selectedTypes, ThemeData theme) {
    if (selectedTypes.isEmpty) return const SizedBox.shrink();

    if (!res.canGenerate) {
      final alternative = _alternativeSettings;
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          children: [
            Text(
              res.errorMessage ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            if (alternative != null)
              TextButton(
                onPressed: () {
                  types = List.of(alternative.matchTypes);
                  _recommendation = alternative;
                  _updateRequirement();
                },
                child: Text(
                  '${alternative.matchTypes.length}面の代替案を適用 '
                  '（${alternative.matchTypes.map((type) => type.displayName).join('・')}）',
                ),
              ),
          ],
        ),
      );
    }

    if (res.predictedRestPlayerNames.isNotEmpty &&
        _availablePartnerPairs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Text(
          '同時出場制限による選外候補:\n${res.predictedRestPlayerNames.join(', ')}',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: theme.colorScheme.primary,
              fontSize: 12,
              fontWeight: FontWeight.bold),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildAutoSettingsSection() {
    final reason = _recommendation?.reason;
    return Column(children: [
      _buildCourtCountDropdown(),
      const SizedBox(height: 12),
      const SizedBox(height: 8),
      _buildPolicySelector(),
      const SizedBox(height: 16),
      _MatchTypeSelector(
        selectedTypes: currentRecommendTypes,
        onAdd: (type) {
          setState(() {
            currentRecommendTypes.add(type);
            _updateRequirement();
          });
        },
        onRemove: (index) {
          setState(() {
            currentRecommendTypes.removeAt(index);
            _updateRequirement();
          });
        },
        checkRequirement: _checkRequirementWithAddType,
      ),
      if (reason != null) ...[
        const SizedBox(height: 8),
        Text(
          _recommendationReasonText(reason),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ]);
  }

  String _recommendationReasonText(AutoMatchReason reason) {
    final courtsByType = <MatchType, int>{};
    for (final type in reason.comparedTypes) {
      courtsByType.update(type, (count) => count + 1, ifAbsent: () => 1);
    }
    final alternative = courtsByType.entries
        .map((entry) => '${entry.key.displayName} ${entry.value}面')
        .join('・');
    return switch (reason) {
      AutoMatchRestReason(
        :final streak,
        :final comparedCount,
        :final recommendedCount
      ) =>
        '$alternativeと比べ、$streak試合連続で休む人が'
            '$comparedCount人から$recommendedCount人に減ります。',
      AutoMatchArrivalReason() => '$alternativeと比べ、今回から参加する選手が多く出場できます。',
      AutoMatchAverageReason() => '$alternativeと比べ、試合後の男女の平均出場回数の差が小さくなります。',
    };
  }

  Widget _buildPartnerRestButton(RequirementResult result) {
    final names = result.predictedRestPlayerNames.isNotEmpty
        ? result.predictedRestPlayerNames
        : [
            for (final (first, second) in _availablePartnerPairs)
              for (final player in [first, second])
                if (_specifiedRestIds.contains(player.id)) player.name,
          ];
    return TextButton.icon(
      onPressed: _showPartnerRestChoices,
      icon: const Icon(Icons.edit_outlined, size: 16),
      label: Text(
        names.isEmpty ? '休む側を選ぶ' : '同時出場制限による選外候補:\n${names.join(', ')}',
        textAlign: TextAlign.center,
      ),
    );
  }

  Future<void> _showPartnerRestChoices() async {
    final pairs = _availablePartnerPairs;
    final specified = _specifiedRestIds;
    final choices = {
      for (final (first, second) in pairs)
        if (specified.contains(first.id))
          first.id: first.id
        else if (specified.contains(second.id))
          first.id: second.id,
    };
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('今回休むメンバー'),
          scrollable: true,
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (first, second) in pairs) ...[
                  Text('${first.name}・${second.name}'),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: choices[first.id] ?? '',
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('自動で決める'),
                      ),
                      for (final player in [first, second])
                        DropdownMenuItem(
                          value: player.id,
                          child: Text('${player.name}が休む',
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (choice) {
                      if (choice == null) return;
                      setDialogState(() {
                        if (choice.isEmpty) {
                          choices.remove(first.id);
                        } else {
                          choices[first.id] = choice;
                        }
                      });
                    },
                  ),
                ],
                TextButton(
                  onPressed: choices.isEmpty
                      ? null
                      : () => setDialogState(choices.clear),
                  child: const Text('休憩指定をリセット'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('適用'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    _partnerRestChoices
      ..clear()
      ..addAll(choices);
    if (isAutoRecommendMode) _refreshAutoRecommendedTypes();
    _updateRequirement();
  }

  Widget _buildManualSettingsSection() {
    return _MatchTypeSelector(
      selectedTypes: types,
      onAdd: (type) {
        setState(() {
          types.add(type);
          _updateRequirement();
        });
      },
      onRemove: (index) {
        setState(() {
          types.removeAt(index);
          _updateRequirement();
        });
      },
      checkRequirement: _checkRequirementWithAddType,
    );
  }

  Widget _buildCourtCountDropdown() {
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      const Text('コート数', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(width: 16),
      DropdownButton<int>(
        value: autoCourtCount,
        items: List.generate(6, (i) => i + 1)
            .map((c) => DropdownMenuItem(value: c, child: Text('$c 面')))
            .toList(),
        onChanged: (v) {
          if (v == null) return;
          setState(() {
            autoCourtCount = v;
            if (isAutoRecommendMode) {
              _refreshAutoRecommendedTypes();
            }
            _updateRequirement();
          });
        },
      ),
    ]);
  }

  Widget _buildPolicySelector() {
    return SegmentedButton<AutoCourtPolicy>(
      segments: AutoCourtPolicy.values
          .map((p) => ButtonSegment(value: p, label: Text(p.displayName)))
          .toList(),
      selected: {autoCourtPolicy},
      onSelectionChanged: (val) => setState(() {
        autoCourtPolicy = val.first;
        if (isAutoRecommendMode) {
          _refreshAutoRecommendedTypes();
        }
        _updateRequirement();
      }),
    );
  }
}

class _MatchTypeSelector extends StatelessWidget {
  final List<MatchType> selectedTypes;
  final Function(MatchType) onAdd;
  final Function(int) onRemove;
  final bool Function(MatchType) checkRequirement;

  const _MatchTypeSelector({
    required this.selectedTypes,
    required this.onAdd,
    required this.onRemove,
    required this.checkRequirement,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text('形式を選択', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: MatchType.values
              .map((type) => _buildAddChip(context, type))
              .toList(),
        ),
        const SizedBox(height: 20),
        if (selectedTypes.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: selectedTypes
                .asMap()
                .entries
                .map((e) => _buildSelectedChip(context, e.key, e.value))
                .toList(),
          ),
      ],
    );
  }

  Widget _buildAddChip(BuildContext context, MatchType type) {
    return ActionChip(
      label: Text(type.displayName,
          style: const TextStyle(fontWeight: FontWeight.bold)),
      onPressed: checkRequirement(type) ? () => onAdd(type) : null,
      avatar: Icon(Icons.add, size: 18, color: _getMatchTypeColor(type)),
      side: BorderSide(color: _getMatchTypeColor(type)),
    );
  }

  Widget _buildSelectedChip(BuildContext context, int index, MatchType type) {
    return InputChip(
      label: Text(type.displayName,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold)),
      onDeleted: () => onRemove(index),
      deleteIconColor: Colors.white,
      backgroundColor: _getMatchTypeColor(type),
      side: BorderSide.none,
    );
  }
}

class _CompactBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _CompactBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
                color: color, fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
