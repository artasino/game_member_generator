import 'package:material_ui/material_ui.dart';

import '../../domain/services/combination_history.dart';

class CombinationHistoryScreen extends StatefulWidget {
  final CombinationHistory history;

  const CombinationHistoryScreen({super.key, required this.history});

  @override
  State<CombinationHistoryScreen> createState() =>
      _CombinationHistoryScreenState();
}

class _CombinationHistoryScreenState extends State<CombinationHistoryScreen> {
  String? _playerId;

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final players = history.players;
    final selected = _playerId;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('組み合わせランキング'),
          bottom: const TabBar(tabs: [
            Tab(text: 'ペア回数'),
            Tab(text: '同じコート'),
            Tab(text: '選手別'),
          ]),
        ),
        body: TabBarView(children: [
          _ranking(byPairs: true),
          _ranking(byPairs: false),
          if (players.isEmpty)
            const Center(child: Text('選手がいません'))
          else
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: DropdownButtonFormField<String>(
                    initialValue: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '選手を選ぶ'),
                    items: [
                      for (final player in players)
                        DropdownMenuItem(
                          value: player.id,
                          child: Text(player.name,
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) => setState(() => _playerId = value),
                  ),
                ),
                Expanded(
                  child: selected == null
                      ? const Center(child: Text('選手を選ぶと、相手ごとの回数を表示します'))
                      : ListView(
                          children: [
                            for (final player
                                in players.where((p) => p.id != selected))
                              ListTile(
                                title: Text(player.name),
                                subtitle: Text(
                                  'ペア ${history.between(selected, player.id).pairs}回'
                                  ' ・ 同じコート ${history.between(selected, player.id).courts}回',
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
        ]),
      ),
    );
  }

  Widget _ranking({required bool byPairs}) {
    final history = widget.history;
    final players = history.players;
    final rows = <({String name, int count})>[];
    for (var i = 0; i < players.length; i++) {
      for (var j = i + 1; j < players.length; j++) {
        final counts = history.between(players[i].id, players[j].id);
        final count = byPairs ? counts.pairs : counts.courts;
        if (count > 0) {
          rows.add(
              (name: '${players[i].name} ・ ${players[j].name}', count: count));
        }
      }
    }
    rows.sort((a, b) {
      final count = b.count.compareTo(a.count);
      return count == 0 ? a.name.compareTo(b.name) : count;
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
    return Column(
      children: [
        if (!byPairs)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('ペアと対戦相手の両方を含みます'),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) => ListTile(
              leading: Text('${ranks[index]}位'),
              title: Text(rows[index].name),
              trailing: Text('${rows[index].count}回'),
            ),
          ),
        ),
      ],
    );
  }
}
