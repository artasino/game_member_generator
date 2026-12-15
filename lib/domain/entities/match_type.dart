import 'gender.dart';

enum MatchType {
  maleDoubles,
  femaleDoubles,
  mixedDoubles,
  fixedDoubles,
}

extension MatchTypeX on MatchType {
  String get displayName {
    switch (this) {
      case MatchType.maleDoubles:
        return 'MD';
      case MatchType.femaleDoubles:
        return 'WD';
      case MatchType.mixedDoubles:
        return 'XD';
      case MatchType.fixedDoubles:
        return 'FD';
    }
  }

  /// 略語に添える日本語の名前
  String get japaneseName {
    switch (this) {
      case MatchType.maleDoubles:
        return '男子ダブルス';
      case MatchType.femaleDoubles:
        return '女子ダブルス';
      case MatchType.mixedDoubles:
        return '混合ダブルス';
      case MatchType.fixedDoubles:
        return '男女問わずダブルス';
    }
  }

  /// この試合形式に必要な男性数
  int get requiredMaleCount {
    switch (this) {
      case MatchType.maleDoubles:
        return 4;
      case MatchType.femaleDoubles:
        return 0;
      case MatchType.mixedDoubles:
        return 2;
      case MatchType.fixedDoubles:
        return 0;
    }
  }

  /// この試合形式に必要な女性数
  int get requiredFemaleCount {
    switch (this) {
      case MatchType.maleDoubles:
        return 0;
      case MatchType.femaleDoubles:
        return 4;
      case MatchType.mixedDoubles:
        return 2;
      case MatchType.fixedDoubles:
        return 0;
    }
  }

  /// 指定した性別がこの試合形式に参加可能か
  bool isAppropriateFor(Gender gender) {
    switch (this) {
      case MatchType.maleDoubles:
        return gender == Gender.male;
      case MatchType.femaleDoubles:
        return gender == Gender.female;
      case MatchType.mixedDoubles:
      case MatchType.fixedDoubles:
        return true;
    }
  }
}

extension MatchTypeIterableX on Iterable<MatchType> {
  /// A player can meet a different number of same-gender players depending
  /// on whether they are placed in same-gender or mixed doubles.
  bool hasVariableCourtCapacity(Gender gender) {
    final doubles =
        gender == Gender.male ? MatchType.maleDoubles : MatchType.femaleDoubles;
    return contains(MatchType.mixedDoubles) && contains(doubles);
  }

  int requiredPlayerCount({required bool isMale}) {
    return fold(
        0,
        (sum, type) =>
            sum + (isMale ? type.requiredMaleCount : type.requiredFemaleCount));
  }
}
