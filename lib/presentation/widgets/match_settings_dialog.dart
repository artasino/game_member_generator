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
        // 作り直しても、その試合の育児担当はそのまま引き継ぐ。
        // 変えたいときは「休む側を選ぶ」から選び直せる。
        final childcare = widget.currentSession!.childcarePlayerIds;
        for (final (first, second) in _availablePartnerPairs) {
          for (final player in [first, second]) {
            if (childcare.contains(player.id)) {
              _partnerRestChoices[first.id] = player.id;
            }
          }
        }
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
      title: const Text('試合の設定', style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: dialogWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: _buildGenderStatsHeader(),
              ),
              const SizedBox(height: 16),
              _buildModeToggle(),
              if (_availablePartnerPairs.isNotEmpty)
                _buildPartnerRestButton(res),
              const SizedBox(height: 16),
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

    // 箱には入れず、1行の文字で見せる。男女の色は人数の数字だけに付ける。
    return Wrap(
      spacing: 24,
      runSpacing: 4,
      children: [
        _GenderCount(
            label: '男子',
            count: maleCount,
            average: maleAvg,
            color: AppColors.male),
        _GenderCount(
            label: '女子',
            count: femaleCount,
            average: femaleAvg,
            color: AppColors.female),
      ],
    );
  }

  Widget _buildModeToggle() {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: true, label: Text('自動')),
          ButtonSegment(value: false, label: Text('手動')),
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
      ),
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
      _buildCourtCountStepper(),
      const SizedBox(height: 12),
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
    return TextButton(
      onPressed: _showPartnerRestChoices,
      child: Text(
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

  /// 自動のときのコート数。名前の大きい数字と −・＋ で選ぶ。
  Widget _buildCourtCountStepper() {
    void change(int count) => setState(() {
          autoCourtCount = count;
          if (isAutoRecommendMode) {
            _refreshAutoRecommendedTypes();
          }
          _updateRequirement();
        });
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      const Text('コート数',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.text)),
      const SizedBox(width: 12),
      IconButton.outlined(
        tooltip: 'コートを減らす',
        onPressed: autoCourtCount > 1 ? () => change(autoCourtCount - 1) : null,
        icon: const Icon(Icons.remove),
      ),
      SizedBox(
        width: 64,
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
              text: '$autoCourtCount',
              style: TextStyle(
                fontFamily: AppFonts.of(context).number,
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            const TextSpan(
              text: ' 面',
              style: TextStyle(fontSize: 14, color: AppColors.text),
            ),
          ]),
          textAlign: TextAlign.center,
        ),
      ),
      IconButton.outlined(
        tooltip: 'コートを増やす',
        onPressed: autoCourtCount < _maxAutoCourtCount
            ? () => change(autoCourtCount + 1)
            : null,
        icon: const Icon(Icons.add),
      ),
    ]);
  }

  Widget _buildPolicySelector() {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<AutoCourtPolicy>(
        showSelectedIcon: false,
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
      ),
    );
  }
}

/// 自動で選べるコート数の上限。
const int _maxAutoCourtCount = 6;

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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 12),
        // 選んだ形式は、箱に入れずに「1 WD　2 XD」と文字で並べる。
        Wrap(
          key: const ValueKey('selected-courts'),
          spacing: 14,
          runSpacing: 4,
          children: [
            for (final (index, type) in selectedTypes.indexed)
              _SelectedCourt(
                index: index,
                type: type,
                onRemove: () => onRemove(index),
              ),
          ],
        ),
        if (selectedTypes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '下の形式を押して、コートを追加してください',
              style: TextStyle(color: AppColors.text),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text(
              '追加',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.text,
              ),
            ),
            const SizedBox(width: 4),
            for (final type in MatchType.values)
              Expanded(
                child: _AddCourtButton(
                  type: type,
                  onPressed: checkRequirement(type) ? () => onAdd(type) : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        const Divider(height: 1),
      ],
    );
  }
}

/// 形式の短い日本語の名前（ボタンや一覧に収まる長さ）。
String _shortTypeName(MatchType type) => switch (type) {
      MatchType.maleDoubles => '男子ダブルス',
      MatchType.femaleDoubles => '女子ダブルス',
      MatchType.mixedDoubles => '混合ダブルス',
      MatchType.fixedDoubles => '男女問わず',
    };

/// 選んだコートの1つ。小さなコート番号と「WD ×」。形式の日本語の名前は長押しで出す。
class _SelectedCourt extends StatelessWidget {
  final int index;
  final MatchType type;
  final VoidCallback onRemove;

  const _SelectedCourt({
    required this.index,
    required this.type,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final number = AppFonts.of(context).number;
    return Tooltip(
      message: '第${index + 1}コート：${_shortTypeName(type)}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // コート番号は小さく控えめにする。大きいと「2面」のような数に見える。
          Text(
            '${index + 1}',
            style: TextStyle(
              fontFamily: number,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            type.displayName,
            style: TextStyle(
              fontFamily: number,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: _getMatchTypeColor(type),
            ),
          ),
          IconButton(
            tooltip: '第${index + 1}コートを外す',
            onPressed: onRemove,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 40),
            icon: const Icon(Icons.close, size: 16, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

/// 形式を選んでコートを1つ足すボタン。「＋MD」。枠も塗りも付けない。
class _AddCourtButton extends StatelessWidget {
  final MatchType type;
  final VoidCallback? onPressed;

  const _AddCourtButton({required this.type, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final color =
        onPressed != null ? _getMatchTypeColor(type) : AppColors.outline;
    return Tooltip(
      message: '${_shortTypeName(type)}を追加',
      child: TextButton(
        key: ValueKey('add-court-${type.displayName}'),
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          foregroundColor: color,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '+ ${type.displayName}',
            style: TextStyle(
              fontFamily: AppFonts.of(context).number,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

/// 「男子 10人　平均 1.6回」。
class _GenderCount extends StatelessWidget {
  final String label;
  final int count;
  final double average;
  final Color color;

  const _GenderCount({
    required this.label,
    required this.count,
    required this.average,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final number = AppFonts.of(context).number;
    return Text.rich(TextSpan(
      style: const TextStyle(fontSize: 14, color: AppColors.text),
      children: [
        TextSpan(
            text: '$label ',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        TextSpan(
          text: '$count',
          style: TextStyle(
            fontFamily: number,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        const TextSpan(text: '人　平均 '),
        TextSpan(
          text: average.toStringAsFixed(1),
          style: TextStyle(fontFamily: number, fontWeight: FontWeight.w700),
        ),
        const TextSpan(text: '回'),
      ],
    ));
  }
}
