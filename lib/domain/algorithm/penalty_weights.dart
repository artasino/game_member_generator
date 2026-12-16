class PenaltyWeights {
  /// 休みや入っている人が全く同じ場合のペナルティ
  static const double identicalSelectionPenalty = 10000000.0;

  /// 連続休み関連のペナルティ
  static const double shortConsecutiveRestPenalty = 100000.0;
  static const double consecutiveRestPenalty = 1000000.0;
  static const double lastTimeRestedGain = 100000.0;

  /// 一緒に休みになった回数に基づくペナルティ（優先度は連続休みより低く、種目より高い位置に設定）
  static const double restTogether = 10000.0;
  static const double restTogetherMaxBonus = 20000.0;

  /// 種目ペナルティ
  static const double typeImbalance = 1000.0;

  /// 混合の実績と期待回数の差による補正の上限（種目ペナルティの比率）。
  static const double mixedOpportunityFactor = 0.35;
  static const double sameTypeAsPrevious = 500.0;

  /// ペア回数ペナルティ
  static const double pairRepeat = 100.0;

  /// 同じコートに入った回数の補正。同性は4倍。
  static const double sameCourt = 8.0;

  static const double sameGenderFactor = 4;
  static const double coverageFactor = 4;

  /// 同じ4人の再登場。直近分は履歴側で重くする。
  static const double quartetRepeat = 60.0;

  /// 顔ぶれの変更で連続休みが増える場合の1人あたりの最低改善点。
  static const double alternativeGainPerRest = 10;

  /// 対戦重複の重み
  static const double opponentRepeat = 5.0;
}
