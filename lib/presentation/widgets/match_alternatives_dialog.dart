import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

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
              TabBar(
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
                      comparison: _ConsecutiveRestSummary(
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

/// 顔ぶれを変える案で、2回以上続けて休むことになる人だけを出す。
/// 誰が出る・休むに変わるかはコートの表を見れば分かるので、
/// 判断に要る「連続休み」だけに絞る。
class _ConsecutiveRestSummary extends StatelessWidget {
  const _ConsecutiveRestSummary({required this.additionalRests});

  final List<AdditionalRest> additionalRests;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final streaks = additionalRests.where((rest) => rest.rounds >= 2).toList()
      ..sort((a, b) => b.rounds.compareTo(a.rounds));
    if (streaks.isEmpty) {
      return Text('連続で休む人はいません', style: theme.textTheme.bodyMedium);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('連続で休む人', style: theme.textTheme.titleSmall),
        for (final rest in streaks) _restTile(context, rest.name, rest.rounds),
      ],
    );
  }

  Widget _restTile(BuildContext context, String name, int rounds) {
    final theme = Theme.of(context);
    // 箱には入れず、連続休みの回数だけを注意の色で目立たせる。
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('$nameさん', style: theme.textTheme.titleMedium),
          Text(
            '$rounds回連続',
            style: theme.textTheme.titleSmall?.copyWith(
              // 連続で休むのは避けたいことなので、注意の色にする。
              color: AppColors.repeatStrong,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
