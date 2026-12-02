import 'dart:math';

import 'package:flutter/material.dart';

import '../notifiers/session_notifier.dart';
import 'match_history_widgets.dart';

class MatchAlternativesDialog extends StatelessWidget {
  const MatchAlternativesDialog({
    super.key,
    required this.normal,
    required this.alternative,
    required this.additionalRests,
  });

  final MatchPreview normal;
  final MatchPreview alternative;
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
          // Use the height left after the dialog lays out its title and actions.
          height: double.infinity,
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
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('この案の試合を含めた回数'),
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
                    _CourtPreview(preview: normal),
                    _CourtPreview(preview: alternative),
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
  const _CourtPreview({required this.preview});

  final MatchPreview preview;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: IgnorePointer(
          child: GamesArea(
            session: preview.history.last,
            allSessions: preview.history,
            pool: preview.pool,
            scale: 1,
            screenWidth: viewport.maxWidth,
            onPlayerTap: (_) {},
            onPlayerLongPress: (_) {},
            showAppearanceCounts: true,
          ),
        ),
      ),
    );
  }
}
