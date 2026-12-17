import '../entities/match_type.dart';
import '../entities/player_with_stats.dart';
import 'session_score.dart';

typedef _CourtKey = (MatchType, String, String, String, String);

/// 1回の探索だけで使う。選手の履歴・種目・採点条件は探索中に変わらない。
class SearchEvaluationCache {
  final _courts = <_CourtKey, GameScore>{};
  final _previous = <int, (_CourtKey, GameScore)>{};
  SearchEvaluationCache() : _fixedPool = false;
  SearchEvaluationCache.forFixedPool() : _fixedPool = true;

  final bool _fixedPool;
  AttendanceScore? _attendance;
  List<PlayerWithStats>? _men;
  List<PlayerWithStats>? _women;

  // 探索状態は休憩者の変更時に新しいリストを作り、位置交換時のみ共有する。
  // 任意の出場者を渡せる単独評価では、休憩者だけから出場者を推定しない。
  AttendanceScore attendance(List<PlayerWithStats> men,
      List<PlayerWithStats> women, AttendanceScore Function() evaluate) {
    if (!_fixedPool) return evaluate();
    if (_attendance != null &&
        identical(men, _men) &&
        identical(women, _women)) {
      if (profile) reusedAttendance++;
      return _attendance!;
    }
    final result = evaluate();
    _men = men;
    _women = women;
    return _attendance = result;
  }

  static const profile = bool.fromEnvironment('SEARCH_PROFILE');
  int unchanged = 0;
  int hits = 0;
  int evaluated = 0;
  int reusedAttendance = 0;

  GameScore court(int index, MatchType type, List<PlayerWithStats> roster,
      GameScore Function(MatchType, List<PlayerWithStats>) evaluate) {
    // 同点時のペアと表示順を保つためIDの順序も含める。
    final key = (type, roster[0].id, roster[1].id, roster[2].id, roster[3].id);
    final last = _previous[index];
    if (last != null && last.$1 == key) {
      if (profile) unchanged++;
      return last.$2;
    }
    var score = _courts[key];
    if (score == null) {
      if (profile) evaluated++;
      if (_courts.length >= 512) _courts.clear();
      score = _courts[key] = evaluate(type, roster);
    } else if (profile) {
      hits++;
    }
    _previous[index] = (key, score);
    return score;
  }
}
