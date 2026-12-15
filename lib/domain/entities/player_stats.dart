import 'match_type.dart';

/// プレイヤーの出場統計を保持するドメインエンティティ
class PlayerStats {
  int courtCount(String otherId) =>
      (partnerCounts[otherId] ?? 0) + (opponentCounts[otherId] ?? 0);

  /// 同じコートに入ることの新しさ。味方・対戦ともに1回と数える。
  double courtNovelty(String otherId) => 1 / (1 + courtCount(otherId));

  OpportunityBalance? get mixedBalance => expectedMixed == null
      ? null
      : OpportunityBalance(
          typeCounts[MatchType.mixedDoubles] ?? 0, expectedMixed!);

  /// 合計出場回数
  final int totalMatches;
  final int expectedAppearancesThousandths;
  final bool awaitingArrival;
  final bool firstArrivalRound;

  /// Lower values have received less than their expected share of court slots.
  int get appearanceBalance =>
      OpportunityBalance(totalMatches, expectedAppearancesThousandths / 1000)
          .thousandths;

  /// 合計お休み回数
  final int totalRests;

  /// 種目別の出場回数
  final Map<MatchType, int> typeCounts;

  /// 通常形式におけるミックスダブルスの累計期待出場回数。
  final double? expectedMixed;

  /// このプレイヤーが過去に出場した4人組の重み付き履歴（キーは正規化した4人組ID）。
  final Map<String, int> quartetWeights;

  /// このプレイヤーが誰と何回ペア（味方）を組んだか (key: Player.id, value: 回数)
  final Map<String, int> partnerCounts;

  /// 前回は2、2ラウンド前は1を加えたペア履歴。
  final Map<String, int> recentPartnerWeights;

  /// このプレイヤーが誰と何回対戦（敵）したか (key: Player.id, value: 回数)
  final Map<String, int> opponentCounts;

  /// 二人とも出場したラウンド数。
  final Map<String, int> coAppearanceCounts;

  /// Rounds both players were eligible and at least one took an ordinary rest.
  final Map<String, int> missedJointAppearances;

  /// Unmet same-gender peer fraction above the eligible gender-group mean.
  final double sameGenderCoverageDeficit;

  final bool hadVariableCourtCapacity;

  /// このプレイヤーが誰と一緒に休んだか (key: Player.id, value: 回数)
  final Map<String, int> restTogetherCounts;

  final Map<String, double> recentOpponentWeights;
  final Map<String, int> recentRestTogetherWeights;

  /// 直近のセッションでお休みだったかどうか
  final bool restedLastTime;

  /// 最後にお休みしてから何試合経過したか (0なら直前がお休み)
  final int sessionsSinceLastRest;

  /// 連続でお休みしている回数 (0なら直前は出場)
  final int consecutiveRests;

  /// 最後に出場した試合のタイプ（一度も出場していない場合はnull）
  final MatchType? lastMatchType;

  PlayerStats({
    required this.totalMatches,
    this.expectedAppearancesThousandths = 0,
    this.awaitingArrival = false,
    this.firstArrivalRound = false,
    required this.totalRests,
    required this.typeCounts,
    this.expectedMixed,
    this.quartetWeights = const {},
    required this.partnerCounts,
    required this.opponentCounts,
    this.coAppearanceCounts = const {},
    this.missedJointAppearances = const {},
    this.sameGenderCoverageDeficit = 0,
    this.hadVariableCourtCapacity = false,
    this.recentPartnerWeights = const {},
    this.recentOpponentWeights = const {},
    this.recentRestTogetherWeights = const {},
    this.restTogetherCounts = const {},
    this.restedLastTime = false,
    this.sessionsSinceLastRest = 99,
    this.consecutiveRests = 0,
    this.lastMatchType,
  });
}

/// 出場・種目に共通の過不足。正なら期待より多く、負なら少ない。
class OpportunityBalance {
  final int actual;
  final double expected;
  const OpportunityBalance(this.actual, this.expected);

  double get difference => actual - expected;
  int get thousandths => (difference * 1000).round();
  double get capped => difference.clamp(-1.0, 1.0);
}
