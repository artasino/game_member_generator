import 'package:flutter/material.dart';

import '../notifiers/session_notifier.dart';
import '../theme/app_colors.dart';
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
    return DefaultTabController(
      length: 2,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        backgroundColor: AppColors.background,
        titleTextStyle: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: AppColors.text,
            ),
        title: const Text('出場案を選ぶ'),
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        content: SizedBox(
          width: 480,
          // Use the height left after the dialog lays out its title and actions.
          height: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TabBar(
                labelPadding: EdgeInsets.symmetric(horizontal: 4),
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.text,
                dividerColor: AppColors.outline,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: AppColors.selected,
                  border: Border.fromBorderSide(
                    BorderSide(color: AppColors.primary, width: 2),
                  ),
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                tabs: [
                  Tab(child: Text('顔ぶれを変える案', textAlign: TextAlign.center)),
                  Tab(child: Text('連続休みを抑える案', textAlign: TextAlign.center)),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _CourtPreview(
                      preview: alternative,
                      additionalRests: additionalRests,
                    ),
                    _CourtPreview(preview: normal),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          Builder(
            builder: (tabContext) => FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final selected = DefaultTabController.of(tabContext).index;
                Navigator.pop(context, selected == 0);
              },
              child: const Text('表示中の案で試合を作る'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CourtPreview extends StatelessWidget {
  const _CourtPreview({
    required this.preview,
    this.additionalRests = const [],
  });

  final MatchPreview preview;
  final List<({String name, int rounds})> additionalRests;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              if (additionalRests.isNotEmpty) ...[
                Text(
                  'この案で連続休みが増える人',
                  style: theme.textTheme.titleSmall,
                ),
                for (final rest in additionalRests)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.rest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            '${rest.name}さん',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.onRest,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            '${rest.rounds}回連続',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: AppColors.onRest,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              Text('ペア回数はこの試合を含む', style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
            ],
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) => SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: IgnorePointer(
                child: GamesArea(
                  session: preview.history.last,
                  allSessions: preview.history,
                  pool: preview.pool,
                  scale: 1,
                  screenWidth: constraints.crossAxisExtent,
                  // The notice above can wrap, so use its laid-out extent.
                  availableHeight: (constraints.viewportMainAxisExtent -
                          constraints.precedingScrollExtent -
                          8)
                      .clamp(0.0, double.infinity),
                  onPlayerTap: (_) {},
                  onPlayerLongPress: (_) {},
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
