import 'player_selection.dart';
import 'player_stats_pool.dart';
import 'player_with_stats.dart';

/// 1つのセッション（1回のマッチメイキング）における全プレイヤーの選抜状態
class MatchSessionSelection {
  final PlayerSelection male;
  final PlayerSelection female;

  // キャッシュ用のフィールド
  bool? _hasConflict;

  MatchSessionSelection({
    required this.male,
    required this.female,
  });

  /// 選出候補の中で、同時出場制限（Excluded Partner）の2人がそろっている組。
  /// 男女のペアも、同じ性別どうしのペアも含む。
  List<(PlayerWithStats, PlayerWithStats)> get conflictPairs {
    final candidates = [...male.allCandidates, ...female.allCandidates];
    final byId = {for (final p in candidates) p.id: p};
    return [
      for (final p in candidates)
        if (byId[p.player.excludedPartnerId] case final partner?)
          if (partner.player.excludedPartnerId == p.id &&
              p.id.compareTo(partner.id) < 0)
            (p, partner),
    ];
  }

  /// 同時出場制限のコンフリクトがあるか
  bool get hasConflict => _hasConflict ??= conflictPairs.isNotEmpty;

  /// コンフリクトを解消し、必要に応じて補充を行う。
  /// [maxRetries] 回まで試行する。
  MatchSessionSelection resolveAndRefill({
    required int requiredMale,
    required int requiredFemale,
    required PlayerStatsPool malePool,
    required PlayerStatsPool femalePool,
    int maxRetries = 5,
  }) {
    MatchSessionSelection current = this;
    int retryCount = 0;

    while (current.hasConflict && retryCount < maxRetries) {
      // 1. コンフリクトしているペアを見つけ、条件の悪い方を排除
      current = current.resolveConflicts();

      // 2. 排除によって不足した人数を元のプールから補充
      current = MatchSessionSelection(
        male: malePool.refillSelection(current.male, requiredMale),
        female: femalePool.refillSelection(current.female, requiredFemale),
      );

      retryCount++;
    }

    return current;
  }

  /// コンフリクトしているペアを見つけ、条件の悪い方を排除した新しい選抜状態を返す
  MatchSessionSelection resolveConflicts() {
    final toRemoveIds = {
      for (final (a, b) in conflictPairs) a.shouldRestOver(b) ? a.id : b.id,
    };
    if (toRemoveIds.isEmpty) return this;

    return MatchSessionSelection(
      male: male.removePlayers(toRemoveIds),
      female: female.removePlayers(toRemoveIds),
    );
  }
}
