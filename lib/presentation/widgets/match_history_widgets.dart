import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../domain/entities/court_settings.dart';
import '../../domain/entities/game.dart';
import '../../domain/entities/gender.dart';
import '../../domain/entities/match_type.dart';
import '../../domain/entities/player.dart';
import '../../domain/entities/player_stats_pool.dart';
import '../../domain/entities/session.dart';
import '../../domain/entities/team.dart';
import '../../domain/services/auto_match_type_service.dart';
import '../notifiers/session_notifier.dart';
import '../theme/app_colors.dart';
import 'common_widgets.dart';

part 'match_court_cards.dart';
part 'match_resting_players.dart';
part 'match_settings_dialog.dart';

class MatchHistoryHeader extends StatelessWidget {
  final Session? session;
  final int total;
  final int? currentIndex;
  final Player? selectedPlayer;
  final Function(int) onIndexChange;
  final VoidCallback onCancelSwap;

  const MatchHistoryHeader({
    super.key,
    this.session,
    required this.total,
    this.currentIndex,
    this.selectedPlayer,
    required this.onIndexChange,
    required this.onCancelSwap,
  });

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final source = selectedPlayer;
    if (source != null) {
      return Row(children: [
        const Icon(Icons.swap_horiz, color: Colors.white, size: 28),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${source.name}さんの交代相手をタップ',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
        TextButton(
            onPressed: onCancelSwap,
            child: const Text('キャンセル', style: TextStyle(color: Colors.white))),
      ]);
    }
    if (session == null) {
      return const Text('HISTORY',
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2));
    }

    final index = currentIndex!;
    final isPastRound = index < total - 1;
    const latestLabel = '最新の試合へ';

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left, color: Colors.white),
          tooltip: '前の試合',
          onPressed: index > 0 ? () => onIndexChange(index - 1) : null,
        ),
        Flexible(
          child: InkWell(
            onTap: isPastRound ? () => onIndexChange(total - 1) : null,
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 48,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'MATCH ${session!.index}',
                      textScaler: textScaler,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      isPastRound ? latestLabel : '$total 試合中 ${index + 1} 試合目',
                      textScaler: textScaler,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: isPastRound ? Colors.white : Colors.white70,
                            decoration:
                                isPastRound ? TextDecoration.underline : null,
                            decorationColor: Colors.white,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right, color: Colors.white),
          tooltip: '次の履歴',
          onPressed: isPastRound ? () => onIndexChange(index + 1) : null,
        ),
      ],
    );
  }
}

typedef MatchSettingsSelection = ({
  CourtSettings settings,
  AutoMatchRecommendation? recommendation,
  Set<String> specifiedRestIds,
});
