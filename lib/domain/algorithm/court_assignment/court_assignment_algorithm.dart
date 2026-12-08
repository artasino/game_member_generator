import 'package:game_member_generator/domain/algorithm/session_score.dart';

import '../../entities/match_type.dart';
import '../../entities/player_with_stats.dart';

/// an interface of optimizing the match from given members.
abstract class CourtAssignmentAlgorithm {
  SessionScore searchBestAssignment({
    required List<MatchType> types,
    required List<PlayerWithStats> mustMales,
    required List<PlayerWithStats> mustFemales,
    required List<PlayerWithStats> candidateMales,
    required List<PlayerWithStats> candidateFemales,
    required int requiredMale,
    required int requiredFemale,
    int? availablePlayerCount,
    List<Set<String>> previousMaleSelections = const [],
    List<Set<String>> previousFemaleSelections = const [],
  });
}

/// 探索を区切り、合間に [pause] を挟めるコート割り当て。
///
/// Web版はIsolateを使えないため、探索が長く続くと画面の更新が止まる。
/// 区切りごとに処理を譲ることで、生成中も表示が動くようにする。
abstract class SlicedCourtAssignmentAlgorithm
    implements CourtAssignmentAlgorithm {
  Future<SessionScore> searchBestAssignmentInSlices({
    required List<MatchType> types,
    required List<PlayerWithStats> mustMales,
    required List<PlayerWithStats> mustFemales,
    required List<PlayerWithStats> candidateMales,
    required List<PlayerWithStats> candidateFemales,
    required int requiredMale,
    required int requiredFemale,
    required Future<void> Function() pause,
    int? availablePlayerCount,
    List<Set<String>> previousMaleSelections = const [],
    List<Set<String>> previousFemaleSelections = const [],
  });
}
