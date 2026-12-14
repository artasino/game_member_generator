import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
import '../../domain/entities/player.dart';
import '../../domain/services/combination_history.dart';

class CombinationHistoryScreen extends StatefulWidget {
  final CombinationHistory history;

  const CombinationHistoryScreen({super.key, required this.history});

  @override
  State<CombinationHistoryScreen> createState() =>
      _CombinationHistoryScreenState();
}

class _CombinationHistoryScreenState extends State<CombinationHistoryScreen> {
  final _search = TextEditingController();
  String? _playerId;
  Gender? _genderFilter;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('組み合わせランキング'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'ペア回数'),
              Tab(text: '同じコート'),
              Tab(text: '選手別'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _ranking(context, byPairs: true),
            _ranking(context, byPairs: false),
            _individual(context),
          ],
        ),
      ),
    );
  }

  Widget _ranking(BuildContext context, {required bool byPairs}) {
    final history = widget.history;
    final players = history.players;
    final rows = <({String first, String second, int count})>[];
    for (var i = 0; i < players.length; i++) {
      for (var j = i + 1; j < players.length; j++) {
        final counts = history.between(players[i].id, players[j].id);
        final count = byPairs ? counts.pairs : counts.courts;
        if (count > 0) {
          rows.add((
            first: _playerLabel(players[i]),
            second: _playerLabel(players[j]),
            count: count,
          ));
        }
      }
    }
    rows.sort((a, b) {
      final count = b.count.compareTo(a.count);
      if (count != 0) return count;
      final first = a.first.compareTo(b.first);
      return first == 0 ? a.second.compareTo(b.second) : first;
    });
    if (rows.isEmpty) {
      return const Center(child: Text('集計できる試合履歴がありません'));
    }
    var rank = 0;
    final ranks = [
      for (var i = 0; i < rows.length; i++)
        if (i == 0 || rows[i].count != rows[i - 1].count)
          rank = i + 1
        else
          rank,
    ];
    return ListView.builder(
      key: PageStorageKey(byPairs ? 'pair-ranking' : 'court-ranking'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: rows.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!byPairs)
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
                  child: Text('ペアと対戦相手の両方を含みます'),
                ),
              _tableHeader(context, [
                const Expanded(flex: 2, child: Text('順位')),
                const Expanded(flex: 7, child: Text('組み合わせ')),
                _numericHeader('回数'),
              ]),
            ],
          );
        }
        final row = rows[index - 1];
        final position = ranks[index - 1];
        final colors = Theme.of(context).colorScheme;
        return _tableRow(context, [
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$position位',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colors.onPrimaryContainer,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 7,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('${row.first} ／ ${row.second}'),
            ),
          ),
          _count(context, row.count, byPairs ? 'ペア' : '同じコート'),
        ]);
      },
    );
  }

  Widget _individual(BuildContext context) {
    final history = widget.history;
    final players = history.players;
    if (players.isEmpty) {
      return const Center(child: Text('選手がいません'));
    }
    final selected =
        players.any((player) => player.id == _playerId) ? _playerId : null;
    final query = _search.text.trim().toLowerCase();
    final groups = <Gender, List<Player>>{
      for (final gender in Gender.values)
        if (_genderFilter == null || _genderFilter == gender) gender: [],
    };
    for (final player in players) {
      if (player.id != selected &&
          (player.name.toLowerCase().contains(query) ||
              player.yomigana.toLowerCase().contains(query))) {
        groups[player.gender]?.add(player);
      }
    }

    return ListView(
      key: const PageStorageKey('individual-ranking'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(selected),
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: '選手を選ぶ'),
          items: [
            for (final player in players)
              DropdownMenuItem(
                value: player.id,
                child: Text(
                  _playerLabel(player),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (value) => setState(() => _playerId = value),
        ),
        if (selected == null)
          const _IndividualMessage('選手を選ぶと、相手ごとの回数を表示します')
        else ...[
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            decoration: InputDecoration(
              labelText: '相手の名前で検索',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '検索をクリア',
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final gender in [null, ...Gender.values])
                  ChoiceChip(
                    label: Text(gender == null ? 'すべて' : _genderLabel(gender)),
                    selected: _genderFilter == gender,
                    onSelected: (_) => setState(() => _genderFilter = gender),
                  ),
              ],
            ),
          ),
          if (groups.values.every((group) => group.isEmpty))
            const _IndividualMessage('条件に一致する相手がいません')
          else ...[
            _tableHeader(context, [
              const Expanded(flex: 5, child: Text('相手')),
              _numericHeader('ペア'),
              _numericHeader('同じコート'),
            ]),
            for (final group in groups.entries)
              if (group.value.isNotEmpty) ...[
                _groupHeading(context, group.key, group.value.length),
                for (final player in group.value)
                  _individualRow(context, selected, player),
              ],
          ],
        ],
      ],
    );
  }

  Widget _individualRow(BuildContext context, String selected, Player player) {
    final counts = widget.history.between(selected, player.id);
    return _tableRow(context, [
      Expanded(flex: 5, child: Text(player.name)),
      _count(context, counts.pairs, 'ペア'),
      _count(context, counts.courts, '同じコート'),
    ]);
  }

  Widget _groupHeading(BuildContext context, Gender gender, int count) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
        child: Text(
          '${_genderLabel(gender)}（$count人）',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _tableHeader(BuildContext context, List<Widget> children) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      header: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: DefaultTextStyle(
          style: (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
            color: colors.onPrimaryContainer,
          ),
          child: Row(children: children),
        ),
      ),
    );
  }

  Widget _tableRow(BuildContext context, List<Widget> children) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(children: children),
    );
  }

  Widget _numericHeader(String label) =>
      Expanded(flex: 3, child: Text(label, textAlign: TextAlign.end));

  Widget _count(BuildContext context, int count, String label) {
    return Expanded(
      flex: 3,
      child: Semantics(
        label: '$label $count回',
        excludeSemantics: true,
        child: Text(
          '$count回',
          textAlign: TextAlign.end,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  late final _ambiguousNames = _duplicateNames();

  Set<String> _duplicateNames() {
    final seen = <String>{};
    return {
      for (final player in widget.history.players)
        if (!seen.add(player.name)) player.name,
    };
  }

  String _playerLabel(Player player) => !_ambiguousNames.contains(player.name)
      ? player.name
      : '${player.name}（${_genderLabel(player.gender)}）';

  String _genderLabel(Gender gender) => gender == Gender.male ? '男性' : '女性';
}

class _IndividualMessage extends StatelessWidget {
  final String message;

  const _IndividualMessage(this.message);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 8),
      child: Text(message, textAlign: TextAlign.center),
    );
  }
}
