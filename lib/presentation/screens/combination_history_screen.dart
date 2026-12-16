import 'package:material_ui/material_ui.dart';

import '../../domain/entities/gender.dart';
import '../../domain/entities/player.dart';
import '../../domain/services/combination_history.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final appBarColor = theme.appBarTheme.backgroundColor ?? colors.primary;
    final appBarText = theme.appBarTheme.foregroundColor ?? colors.onPrimary;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('組み合わせランキング'),
          backgroundColor: appBarColor,
          foregroundColor: appBarText,
          bottom: TabBar(
            labelColor: appBarText,
            unselectedLabelColor: appBarText,
            labelStyle: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w500,
            ),
            indicatorColor: appBarText,
            indicatorWeight: 3,
            dividerColor: Colors.transparent,
            labelPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            tabs: const [
              Tab(text: 'ペア回数'),
              Tab(text: '同じコート'),
              Tab(text: '選手別'),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: TabBarView(
                children: [
                  _ranking(context, byPairs: true),
                  _ranking(context, byPairs: false),
                  _individual(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _ranking(BuildContext context, {required bool byPairs}) {
    final history = widget.history;
    final players = history.players;
    final rows = <({Player first, Player second, int count})>[];
    for (var i = 0; i < players.length; i++) {
      for (var j = i + 1; j < players.length; j++) {
        final counts = history.between(players[i].id, players[j].id);
        final count = byPairs ? counts.pairs : counts.courts;
        if (count > 0) {
          rows.add((
            first: players[i],
            second: players[j],
            count: count,
          ));
        }
      }
    }
    rows.sort((a, b) {
      final count = b.count.compareTo(a.count);
      if (count != 0) return count;
      final first = _playerLabel(a.first).compareTo(_playerLabel(b.first));
      return first == 0
          ? _playerLabel(a.second).compareTo(_playerLabel(b.second))
          : first;
    });
    if (rows.isEmpty) {
      return const _RankingMessage(
        '集計できる試合履歴がありません',
        icon: Icons.history,
      );
    }
    // 同じ回数の組をまとめ、回数を見出しにする。同じ順位が何行も続くより、
    // 何回の組が誰と誰かが一目で分かる。
    final items = <Object>[];
    for (var i = 0; i < rows.length; i++) {
      if (i == 0 || rows[i].count != rows[i - 1].count) {
        items.add(rows[i].count);
      }
      items.add(rows[i]);
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return CustomScrollView(
      key: PageStorageKey(byPairs ? 'pair-ranking' : 'court-ranking'),
      slivers: [
        SliverPadding(
          padding: _listPadding,
          sliver: SliverMainAxisGroup(
            slivers: [
              if (!byPairs)
                SliverToBoxAdapter(
                  child: Text(
                    'ペアと対戦相手の両方を含みます',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  if (item is int) return _countHeading(context, item);
                  final row =
                      item as ({Player first, Player second, int count});
                  final next = index + 1 < items.length ? items[index + 1] : 0;
                  return _rankingRow(context, row.first, row.second,
                      divider: next is! int);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _countHeading(BuildContext context, int count) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: 2),
        child: Text(
          '$count回',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  Widget _rankingRow(
    BuildContext context,
    Player first,
    Player second, {
    required bool divider,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: divider
              ? BorderSide(color: colors.outlineVariant)
              : BorderSide.none,
        ),
      ),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(
              text: _playerLabel(first), style: _nameStyle(context, first)),
          TextSpan(
            text: ' ／ ',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          TextSpan(
            text: _playerLabel(second),
            style: _nameStyle(context, second),
          ),
        ]),
        style: const TextStyle(fontSize: 18),
      ),
    );
  }

  static const _listPadding = EdgeInsets.fromLTRB(
    AppSpacing.lg,
    AppSpacing.md,
    AppSpacing.lg,
    AppSpacing.xl,
  );

  Widget _individual(BuildContext context) {
    final history = widget.history;
    final players = history.players;
    if (players.isEmpty) {
      return const _RankingMessage('選手がいません', icon: Icons.people_outline);
    }
    final selectedPlayer =
        players.where((player) => player.id == _playerId).firstOrNull;
    final selected = selectedPlayer?.id;
    final query = _search.text.trim().toLowerCase();
    // 選んだ人と同じ性別の相手を先に並べる。
    final genders = [
      if (selectedPlayer != null) selectedPlayer.gender,
      for (final gender in Gender.values)
        if (gender != selectedPlayer?.gender) gender,
    ];
    final groups = <Gender, List<Player>>{
      for (final gender in genders) gender: [],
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
      padding: _listPadding,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(selected),
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: '選手を選ぶ'),
          style: Theme.of(context).textTheme.titleMedium,
          items: [
            for (final player in players)
              DropdownMenuItem(
                value: player.id,
                child: Text(
                  _playerLabel(player),
                  overflow: TextOverflow.ellipsis,
                  style: _nameStyle(context, player),
                ),
              ),
          ],
          onChanged: (value) => setState(() => _playerId = value),
        ),
        if (selected != null) ...[
          const SizedBox(height: AppSpacing.sm),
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
        ],
        const SizedBox(height: AppSpacing.md),
        if (selected == null)
          const _RankingMessage(
            '選手を選ぶと、相手ごとの回数を表示します',
            icon: Icons.person_search_outlined,
          )
        else if (groups.values.every((group) => group.isEmpty))
          const _RankingMessage(
            '条件に一致する相手がいません',
            icon: Icons.search_off,
          )
        else ...[
          _tableHeader(context, const [
            Expanded(flex: 5, child: Text('相手')),
            Expanded(flex: 3, child: Text('ペア', textAlign: TextAlign.end)),
            Expanded(flex: 3, child: Text('同じコート', textAlign: TextAlign.end)),
          ]),
          for (final group in groups.entries)
            if (group.value.isNotEmpty) ...[
              _groupHeading(context, group.key, group.value.length),
              for (var i = 0; i < group.value.length; i++)
                _individualRow(
                  context,
                  selected,
                  group.value[i],
                  divider: i + 1 < group.value.length,
                ),
            ],
        ],
      ],
    );
  }

  Widget _individualRow(
    BuildContext context,
    String selected,
    Player player, {
    required bool divider,
  }) {
    final counts = widget.history.between(selected, player.id);
    return _tableRow(
      context,
      [
        Expanded(
          flex: 5,
          child: Text(
            _playerLabel(player),
            style: _nameStyle(context, player).copyWith(fontSize: 18),
          ),
        ),
        _count(context, counts.pairs, 'ペア'),
        _count(context, counts.courts, '同じコート'),
      ],
      last: !divider,
    );
  }

  TextStyle _nameStyle(BuildContext context, Player player) {
    final theme = Theme.of(context);
    final genderColor = GenderTheme.getColor(player.gender);
    return TextStyle(
      fontFamily: AppFonts.of(context).name,
      fontWeight: FontWeight.w400,
      color: theme.brightness == Brightness.dark
          ? Color.lerp(genderColor, theme.colorScheme.onSurface, 0.45)
          : genderColor,
    );
  }

  Widget _groupHeading(BuildContext context, Gender gender, int count) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: 2),
        child: Text(
          '${_genderLabel(gender)}（$count人）',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: GenderTheme.getColor(gender),
          ),
        ),
      ),
    );
  }

  Widget _tableHeader(BuildContext context, List<Widget> children) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: DefaultTextStyle(
        style: (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        child: Row(children: children),
      ),
    );
  }

  Widget _tableRow(
    BuildContext context,
    List<Widget> children, {
    bool last = false,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: last
              ? BorderSide.none
              : BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: Row(children: children),
    );
  }

  Widget _count(BuildContext context, int count, String label) {
    final theme = Theme.of(context);
    return Expanded(
      flex: 3,
      child: Semantics(
        label: '$label $count回',
        excludeSemantics: true,
        child: Text(
          '$count回',
          textAlign: TextAlign.end,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: count == 0 ? FontWeight.w400 : FontWeight.w700,
            color: count == 0 ? theme.colorScheme.onSurfaceVariant : null,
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

class _RankingMessage extends StatelessWidget {
  final String message;
  final IconData icon;

  const _RankingMessage(this.message, {required this.icon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.xl,
          horizontal: AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
