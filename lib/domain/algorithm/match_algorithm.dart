import '../entities/game.dart';
import '../entities/match_type.dart';
import '../entities/player_stats_pool.dart';

/// マッチメイキングアルゴリズムのインターフェース
abstract class MatchAlgorithm {
  /// 与えられたプレイヤー候補と試合形式に基づいて試合を生成する
  List<Game> generateMatches({
    required List<MatchType> matchTypes,
    required PlayerStatsPool playerPool,
  });
}

/// 探索を区切り、合間に [pause] を挟める試合生成。
///
/// Web版で生成中も画面の更新を止めないために使う。結果は [generateMatches] と同じ。
abstract class SlicedMatchAlgorithm implements MatchAlgorithm {
  Future<List<Game>> generateMatchesInSlices({
    required List<MatchType> matchTypes,
    required PlayerStatsPool playerPool,
    required Future<void> Function() pause,
  });
}
