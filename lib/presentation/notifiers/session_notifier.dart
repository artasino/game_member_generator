import 'package:material_ui/material_ui.dart';

import '../../domain/entities/court_settings.dart';
import '../../domain/entities/game.dart';
import '../../domain/entities/match_type.dart';
import '../../domain/entities/player.dart';
import '../../domain/entities/player_stats_pool.dart';
import '../../domain/entities/session.dart';
import '../../domain/repository/court_settings_repository.dart';
import '../../domain/repository/player_repository/player_repository.dart';
import '../../domain/repository/session_repository/session_history_repository.dart';
import '../../domain/services/auto_match_type_service.dart';
import '../../domain/services/match_alternative.dart';
import '../../domain/services/match_generation_planner.dart';
import '../../domain/services/match_making_service.dart';
import '../../domain/services/match_requirement_service.dart';
import '../../domain/services/player_stats_calculator.dart';

export '../../domain/services/match_requirement_service.dart'
    show RequirementResult;

typedef MatchPreview = ({
  List<Session> history,
  PlayerStatsPool pool,
});

typedef ConfirmMatchAlternatives = Future<bool?> Function(
  List<Game> normal,
  List<Game> alternative,
  List<AdditionalRest> additionalRests,
);

/// 手動の入れ替えで試合タイプが変わったコート。
class CourtTypeChange {
  /// コートの番号（1から）。
  final int courtNumber;
  final MatchType from;
  final MatchType to;

  const CourtTypeChange({
    required this.courtNumber,
    required this.from,
    required this.to,
  });

  /// 画面に出す短い通知。
  String get message => '第$courtNumberコートが${to.japaneseName}に変わりました';
}

/// 試合履歴（セッション）の状態管理と統計計算を行うNotifier
class SessionNotifier extends ChangeNotifier {
  final SessionHistoryRepository sessionRepository;
  final CourtSettingsRepository courtSettingsRepository;
  final PlayerRepository _playerRepository;
  final PlayerStatsCalculator playerStatsCalculator;
  final MatchRequirementService _requirementService;
  final MatchGenerationPlanner _generationPlanner;

  List<Session> _sessions = [];
  final List<List<Session>> _undoStack = [];
  Future<void>? _pendingHistoryMutation;

  /// 保存されている全セッション（試合履歴）のリスト
  List<Session> get sessions => _sessions;
  bool get canUndo => _undoStack.isNotEmpty;

  PlayerStatsPool _cachedPool = PlayerStatsPool([]);
  List<Player> _allPlayersCache = [];
  final Map<int, PlayerStatsPool> _scopedPoolCache = {};
  final Map<int, PlayerStatsPool> _recalculationPoolCache = {};

  /// 全プレイヤーの出場統計プールを返す
  PlayerStatsPool get playerStatsPool => _cachedPool;

  // コンフリクト影響評価のキャッシュ
  final Map<String, RequirementResult> _requirementCache = {};

  // 生成中フラグ
  bool _isGenerating = false;
  String? _declinedRotationConfiguration;
  Future<void>? _initialRefresh;

  bool get isGenerating => _isGenerating;

  SessionNotifier({
    required this.sessionRepository,
    required this.courtSettingsRepository,
    required PlayerRepository playerRepository,
    required MatchMakingService matchMakingService,
    PlayerStatsCalculator? playerStatsCalculator,
    MatchRequirementService? requirementService,
  })  : _playerRepository = playerRepository,
        playerStatsCalculator =
            playerStatsCalculator ?? PlayerStatsCalculator(),
        _requirementService =
            requirementService ?? const MatchRequirementService(),
        _generationPlanner =
            MatchGenerationPlanner(matchMakingService.generateMatchSession) {
    _initialRefresh = _refresh().then((_) {
      _initialRefresh = null;
    });
  }

  /// 現在のアクティブプレイヤーで、指定された試合形式が組めるかチェックする
  RequirementResult checkRequirements(List<MatchType> types,
      {bool silent = false}) {
    final counts = _requirementService.calculateRequired(types);
    final cacheKey = '${counts.male}-${counts.female}-${counts.flexible}';

    if (!silent && _requirementCache.containsKey(cacheKey)) {
      return _requirementCache[cacheKey]!;
    }

    final result =
        _requirementService.check(types, _cachedPool, silent: silent);
    if (!silent) {
      _requirementCache[cacheKey] = result;
    }
    return result;
  }

  Future<void> onPlayersUpdated() => _serializeHistoryMutation(() async {
        await _updateStats();
        notifyListeners();
      });

  Future<void> _updateStats() async {
    final allPlayers = await _playerRepository.getAll();
    _allPlayersCache = allPlayers;
    _cachedPool = _buildPoolForSessions(allPlayers, _sessions);
    _invalidateStatsCaches();
  }

  /// 指定セッション(含む)までの履歴のみを使って統計プールを作る
  PlayerStatsPool getPlayerStatsPoolUpToSession(int sessionIndex) {
    final cached = _scopedPoolCache[sessionIndex];
    if (cached != null) {
      return cached;
    }

    final scopedSessions = _sessions
        .where((session) => session.index <= sessionIndex)
        .toList(growable: false);
    final pool = _buildPoolForSessions(_allPlayersCache, scopedSessions);
    _scopedPoolCache[sessionIndex] = pool;
    return pool;
  }

  MatchPreview previewMatchHistory(List<Game> games) {
    final playingIds = {
      for (final game in games) ...[
        game.teamA.player1.id,
        game.teamA.player2.id,
        game.teamB.player1.id,
        game.teamB.player2.id,
      ],
    };
    final history = [
      ..._sessions,
      Session(
        _sessions.length + 1,
        games,
        restingPlayers: _allPlayersCache
            .where((p) =>
                p.isActive &&
                p.hasArrivedBy(_sessions.length + 1) &&
                !playingIds.contains(p.id))
            .toList(),
      ),
    ];
    return (
      history: history,
      pool: _buildPoolForSessions(_allPlayersCache, history),
    );
  }

  PlayerStatsPool _buildPoolForSessions(
    List<Player> allPlayers,
    List<Session> sessionsForStats,
  ) {
    return playerStatsCalculator.buildPool(
      allPlayers: allPlayers,
      sessions: sessionsForStats,
    );
  }

  Future<void> _refresh() async {
    final fetchedSessions = await sessionRepository.getAll();
    _sessions = List.from(fetchedSessions);
    _invalidateStatsCaches();
    await _updateStats();
    notifyListeners();
  }

  PlayerStatsPool getPlayerStatsPoolForRecalculation(int sessionIndex) =>
      _recalculationPoolCache.putIfAbsent(
        sessionIndex,
        () => _buildPoolForSessions(
          _allPlayersCache,
          // 作り直す試合より前だけを見る。後の試合まで含めると、
          // その時点では起きていない休みや出場回数で選んでしまう。
          _sessions.where((s) => s.index < sessionIndex).toList(),
        ),
      );

  AutoMatchRecommendation? recommendAutoCourts(
    int courts,
    AutoCourtPolicy policy, {
    Set<String> specifiedRestIds = const {},
  }) =>
      _generationPlanner.recommendAutoCourts(
        _cachedPool,
        _sessions,
        courts,
        policy,
        specifiedRestIds: specifiedRestIds,
      );

  Future<void> recalculateSession(
    int sessionIndex,
    CourtSettings settings, {
    AutoMatchRecommendation? recommendation,
    Set<String> specifiedRestIds = const {},
    bool keepApprovedRests = true,
  }) async {
    if (_isGenerating) return;
    _isGenerating = true;
    notifyListeners();

    try {
      await _initialRefresh;
      final history = _sessions;
      final current =
          history.where((entry) => entry.index == sessionIndex).firstOrNull;
      if (current == null) return;
      final approvedRestIds =
          keepApprovedRests ? current.approvedRestIds : const <String>{};
      final poolForGeneration = getPlayerStatsPoolForRecalculation(
        sessionIndex,
      );
      final generated = await _generationPlanner.recalculate(
        settings,
        poolForGeneration,
        recommendation: recommendation,
        specifiedRestIds: specifiedRestIds,
        approvedRestIds: approvedRestIds,
      );
      final updatedSession = Session(
        sessionIndex,
        generated.result.games,
        restingPlayers: generated.result.restingPlayers,
        childcarePlayerIds: generated.childcareIds,
        approvedRestIds: approvedRestIds,
      );
      await _serializeHistoryMutation(() async {
        if (!identical(history, _sessions)) return;
        await _updateStoredSession(updatedSession);
      });
    } finally {
      _isGenerating = false;
      notifyListeners();
    }
  }

  Future<int?> generateSessionWithSettings(
    CourtSettings settings, {
    AutoMatchRecommendation? recommendation,
    Set<String> specifiedRestIds = const {},
    ConfirmMatchAlternatives? confirmRotationException,
    ConfirmMatchAlternatives? confirmChildcareException,
  }) async {
    if (_isGenerating) return null;
    _isGenerating = true;
    notifyListeners();

    try {
      await _initialRefresh;
      final pool = _cachedPool;
      final history = _sessions;
      bool isCurrent() =>
          identical(pool, _cachedPool) && identical(history, _sessions);

      final plan = await _generationPlanner.plan(
        settings: settings,
        pool: pool,
        history: history,
        isCurrent: isCurrent,
        recommendation: recommendation,
        specifiedRestIds: specifiedRestIds,
        declinedRotationConfiguration: _declinedRotationConfiguration,
        offerRotationAlternative: confirmRotationException != null,
        offerChildcareAlternative: confirmChildcareException != null,
      );
      if (plan == null || !isCurrent()) return null;

      var selected = plan.normal;
      var approvedRestIds = const <String>{};
      var declinedConfiguration = plan.declinedRotationConfiguration;
      final alternative = plan.alternative;
      if (alternative != null) {
        final confirm = switch (alternative.kind) {
          MatchAlternativeKind.childcare => confirmChildcareException!,
          MatchAlternativeKind.rotation => confirmRotationException!,
        };
        final accepted = await confirm(
          plan.normal.result.games,
          alternative.option.result.games,
          alternative.additionalRests,
        );
        if (accepted == null || !isCurrent()) return null;
        if (accepted) {
          selected = alternative.option;
          approvedRestIds =
              alternative.additionalRests.map((rest) => rest.playerId).toSet();
          declinedConfiguration = null;
        }
      }

      return await _saveGeneratedSession(
        selected.settings,
        selected.result,
        isCurrent: isCurrent,
        childcareIds: selected.childcareIds,
        approvedRestIds: approvedRestIds,
        declinedConfiguration: declinedConfiguration,
      );
    } finally {
      _isGenerating = false;
      notifyListeners();
    }
  }

  Future<int?> _saveGeneratedSession(
    CourtSettings settings,
    MatchGenerationResult generated, {
    required bool Function() isCurrent,
    Set<String> childcareIds = const {},
    Set<String> approvedRestIds = const {},
    String? declinedConfiguration,
  }) =>
      _serializeHistoryMutation(() async {
        if (!isCurrent()) return null;
        await courtSettingsRepository.update(settings);
        final nextIndex = _sessions.length + 1;
        final newSession = Session(
          nextIndex,
          generated.games,
          restingPlayers: generated.restingPlayers,
          childcarePlayerIds: childcareIds,
          approvedRestIds: approvedRestIds,
        );

        await _commitHistory([
          ..._sessions,
          newSession,
        ], persist: () => sessionRepository.add(newSession));
        _declinedRotationConfiguration = declinedConfiguration;
        return nextIndex;
      });

  /// 2人の選手を入れ替える。男女の構成が変わって試合タイプが変わったコートを返す。
  Future<List<CourtTypeChange>> swapPlayers(
          Session session, Player p1, Player p2) =>
      _serializeHistoryMutation(() async {
        final index = _sessions.indexWhere((s) => s.index == session.index);
        if (index == -1 || !identical(session, _sessions[index])) {
          return const <CourtTypeChange>[];
        }
        final newGames = session.games
            .map((game) => game.swapPlayers(p1, p2))
            .toList(growable: false);
        final changes = [
          for (var i = 0; i < newGames.length; i++)
            if (newGames[i].type != session.games[i].type)
              CourtTypeChange(
                courtNumber: i + 1,
                from: session.games[i].type,
                to: newGames[i].type,
              ),
        ];

        final newResting = session.restingPlayers.map((player) {
          if (player.id == p1.id) return p2;
          if (player.id == p2.id) return p1;
          return player;
        }).toList(growable: false);

        final updated = session.copyWith(
          games: newGames,
          restingPlayers: newResting,
        );
        final next = List<Session>.of(_sessions)..[index] = updated;
        await _commitHistory(
          next,
          persist: () => sessionRepository.update(updated),
        );
        return changes;
      });

  Future<void> updateSession(Session session) =>
      _serializeHistoryMutation(() => _updateStoredSession(session));

  Future<void> _updateStoredSession(Session session) async {
    final index = _sessions.indexWhere((s) => s.index == session.index);
    if (index == -1) return;
    final next = List<Session>.of(_sessions)..[index] = session;
    await _commitHistory(next,
        persist: () => sessionRepository.update(session));
  }

  Future<void> clearHistory() => _serializeHistoryMutation(() async {
        if (_sessions.isEmpty) return;
        await _commitHistory([]);
        _declinedRotationConfiguration = null;
      });

  Future<void> deleteSession(int sessionIndex) =>
      _serializeHistoryMutation(() async {
        if (_sessions.every((session) => session.index != sessionIndex)) return;
        final remaining = _sessions.where((s) => s.index != sessionIndex);
        final reindexed = [
          for (final (index, session) in remaining.indexed)
            session.copyWith(index: index + 1),
        ];
        await _commitHistory(reindexed);
      });

  Future<void> revertToPreviousState() => _serializeHistoryMutation(() async {
        if (_undoStack.isEmpty) return;
        await _commitHistory(_undoStack.last, undo: true);
      });

  Future<T> _serializeHistoryMutation<T>(Future<T> Function() mutate) {
    final pending = _pendingHistoryMutation;

    Future<T> run() async {
      if (pending != null) await pending;
      await _initialRefresh;
      return mutate();
    }

    final result = run();
    final completion = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    _pendingHistoryMutation = completion;
    completion.whenComplete(() {
      if (identical(_pendingHistoryMutation, completion)) {
        _pendingHistoryMutation = null;
      }
    });
    return result;
  }

  Future<void> _commitHistory(
    List<Session> next, {
    Future<void> Function()? persist,
    bool undo = false,
  }) async {
    final players = await _playerRepository.getAll();
    final pool = _buildPoolForSessions(players, next);
    await (persist?.call() ?? sessionRepository.replaceAll(next));
    if (undo) {
      _undoStack.removeLast();
    } else {
      _pushUndoState();
    }
    _sessions = next;
    _allPlayersCache = players;
    _cachedPool = pool;
    _invalidateStatsCaches();
    notifyListeners();
  }

  void _invalidateStatsCaches() {
    _scopedPoolCache.clear();
    _recalculationPoolCache.clear();
    _requirementCache.clear();
  }

  void _pushUndoState() {
    _undoStack.add(_cloneSessions(_sessions));
    if (_undoStack.length > 30) {
      _undoStack.removeAt(0);
    }
  }

  List<Session> _cloneSessions(List<Session> sessions) {
    return sessions
        .map((s) => s.copyWith(
              games: List.of(s.games),
              restingPlayers: List.of(s.restingPlayers),
            ))
        .toList(growable: false);
  }

  Future<CourtSettings> getCurrentSettings() async {
    await _initialRefresh;
    return courtSettingsRepository.get();
  }
}
