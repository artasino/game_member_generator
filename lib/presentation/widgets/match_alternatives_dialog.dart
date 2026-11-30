import 'dart:math';

import 'package:flutter/material.dart';

import '../../domain/entities/game.dart';
import '../../domain/entities/match_type.dart';
import '../../domain/entities/team.dart';

class MatchAlternativesDialog extends StatelessWidget {
  const MatchAlternativesDialog({
    super.key,
    required this.normal,
    required this.alternative,
    required this.additionalRests,
  });

  final List<Game> normal;
  final List<Game> alternative;
  final List<({String name, int rounds})> additionalRests;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    return DefaultTabController(
      length: 2,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        title: const Text('どちらの出場案を選びますか？'),
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        content: SizedBox(
          width: 480,
          height: min(420, screenHeight * 0.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (additionalRests.isNotEmpty)
                ConstrainedBox(
                  constraints:
                      BoxConstraints(maxHeight: min(100, screenHeight * 0.15)),
                  child: SingleChildScrollView(
                    child: Text([
                      '顔ぶれを変える案で連続休みになるメンバー',
                      for (final rest in additionalRests)
                        '${rest.name}さん（${rest.rounds}回連続休み）',
                    ].join('\n')),
                  ),
                ),
              const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: '連続休みを抑える案'),
                  Tab(text: '顔ぶれを変える案'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _CourtPreview(games: normal),
                    _CourtPreview(games: alternative),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('連続休みを抑える'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('顔ぶれを変える'),
          ),
        ],
      ),
    );
  }
}

class _CourtPreview extends StatelessWidget {
  const _CourtPreview({required this.games});

  final List<Game> games;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: games.length,
      separatorBuilder: (_, __) => const Divider(),
      itemBuilder: (context, index) {
        final game = games[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'コート ${index + 1} · ${game.type.displayName}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(_pair(game.teamA)),
            const Text('対'),
            Text(_pair(game.teamB)),
          ],
        );
      },
    );
  }

  String _pair(Team team) => '${team.player1.name}・${team.player2.name}';
}
