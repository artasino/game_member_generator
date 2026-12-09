import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

import '../../domain/entities/player.dart';
import '../../domain/entities/session.dart';
import '../../domain/services/match_alternative.dart';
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
  final List<AdditionalRest> additionalRests;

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
                  borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg)),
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
                      comparison: _AlternativeRosterSummary(
                        normal: normal.history.last,
                        alternative: alternative.history.last,
                        additionalRests: additionalRests,
                      ),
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
    this.comparison,
  });

  final MatchPreview preview;
  final Widget? comparison;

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
              if (comparison != null) ...[
                comparison!,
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

class _AlternativeRosterSummary extends StatelessWidget {
  const _AlternativeRosterSummary({
    required this.normal,
    required this.alternative,
    required this.additionalRests,
  });

  final Session normal;
  final Session alternative;
  final List<AdditionalRest> additionalRests;

  static Map<String, Player> _lineup(Session session) => {
        for (final game in session.games)
          for (final player in [
            game.teamA.player1,
            game.teamA.player2,
            game.teamB.player1,
            game.teamB.player2,
          ])
            player.id: player,
      };

  static Set<(String, String)> _pairs(Session session) => {
        for (final game in session.games)
          for (final team in [game.teamA, game.teamB])
            if (team.player1.id.compareTo(team.player2.id) <= 0)
              (team.player1.id, team.player2.id)
            else
              (team.player2.id, team.player1.id),
      };

  @override
  Widget build(BuildContext context) {
    final previous = _lineup(normal);
    final proposed = _lineup(alternative);
    final playing = proposed.values.where((p) => !previous.containsKey(p.id));
    final resting = {
      for (final player in previous.values)
        if (!proposed.containsKey(player.id)) player.id: player.name,
    };
    final extraById = {for (final rest in additionalRests) rest.playerId: rest};
    final otherRests =
        additionalRests.where((rest) => !resting.containsKey(rest.playerId));
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (playing.isEmpty && resting.isEmpty)
          Text(
            setEquals(_pairs(normal), _pairs(alternative))
                ? '出場メンバーは同じです'
                : '出場メンバーは同じで、ペアが変わります',
            style: theme.textTheme.bodyMedium,
          ),
        if (resting.isNotEmpty) ...[
          if (playing.isNotEmpty) const SizedBox(height: 8),
          Text('休憩に変わる', style: theme.textTheme.titleSmall),
          for (final entry in resting.entries)
            _restTile(context, entry.value, extraById[entry.key]?.rounds),
        ],
        if (playing.isNotEmpty) ...[
          if (resting.isNotEmpty) const SizedBox(height: 8),
          Text('出場に変わる', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            playing.map((p) => '${p.name}さん').join('、'),
            style:
                theme.textTheme.titleMedium?.copyWith(color: AppColors.primary),
          ),
        ],
        if (otherRests.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('連続休みが増える人', style: theme.textTheme.titleSmall),
          for (final rest in otherRests)
            _restTile(context, rest.name, rest.rounds),
        ],
      ],
    );
  }

  Widget _restTile(BuildContext context, String name, int? rounds) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.rest,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              '$nameさん',
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: AppColors.onRest),
            ),
          ),
          if (rounds != null) ...[
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                '$rounds回連続',
                textAlign: TextAlign.end,
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: AppColors.onRest),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
