import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';

import '../../domain/entities/gender.dart';
import '../../domain/entities/player.dart';
import '../../domain/repository/player_repository/player_repository.dart';
import '../../domain/services/practice_prep.dart';
import '../services/player_exchange_service.dart';
import 'session_notifier.dart';

class DuplicatePlayerNameException implements Exception {
  const DuplicatePlayerNameException();

  static const message = '全く同じ名前があります。区別できる名前をつけてください';

  @override
  String toString() => message;
}

class FixedPartnerUnavailableException implements Exception {
  const FixedPartnerUnavailableException();
}

class PlayerNotifier extends ChangeNotifier {
  final PlayerRepository repository;
  final PlayerExchangeService _exchangeService = PlayerExchangeService();
  List<Player> _players = [];
  SessionNotifier? _sessionNotifier;
  Future<void> _pendingNameWrite = Future.value();

  PlayerNotifier(this.repository) {
    ready = _refresh();
  }

  /// 保存しているメンバーを最初に読み終えたら終わる。
  late final Future<void> ready;

  void setSessionNotifier(SessionNotifier notifier) {
    _sessionNotifier = notifier;
  }

  List<Player> get players => _players;

  Future<void> _publishPlayers(List<Player> nextPlayers) async {
    _players = nextPlayers;
    notifyListeners();
    await _sessionNotifier?.onPlayersUpdated();
  }

  Future<void> _refresh() async {
    final snapshot = await repository.getAll();
    await _publishPlayers(snapshot);
  }

  String? getPlayerNameById(String id) {
    return _players.firstWhereOrNull((p) => p.id == id)?.name;
  }

  Future<bool> addPlayer(Player player) => _writeNames(() async {
        final snapshot = await repository.getAll();
        _validateNames(snapshot, [player]);

        await repository.add(player);
        await _publishPlayers([...snapshot, player]);
        return true;
      });

  Future<(int added, int skipped)> addPlayersBulk(List<Player> players) =>
      _writeNames(() async {
        final snapshot = await repository.getAll();
        final existingIds = snapshot.map((p) => p.id).toSet();
        final playersToAdd = <Player>[];
        int skipped = 0;

        for (final player in players) {
          if (!existingIds.add(player.id)) {
            skipped++;
            continue;
          }
          playersToAdd.add(player);
        }

        _validateNames(snapshot, playersToAdd);
        if (playersToAdd.isNotEmpty) {
          await repository.addAll(playersToAdd);
        }

        await _publishPlayers([...snapshot, ...playersToAdd]);
        return (playersToAdd.length, skipped);
      });

  Future<void> updatePlayer(Player player) => _writeNames(() async {
        final snapshot = await repository.getAll();
        _validateNames(snapshot, [player]);
        final current = snapshot.firstWhereOrNull((p) => p.id == player.id);
        if (current == null) return;
        await repository.update(player.copyWith(
          sameGenderPartnerId: current.sameGenderPartnerId,
          mixedPartnerId: current.mixedPartnerId,
        ));
        await _refresh();
      });

  Future<void> savePlayerWithFixedPairs(
    Player player, {
    required bool isNew,
  }) =>
      _writeNames(() async {
        final snapshot = await repository.getAll();
        final roster = {for (final member in snapshot) member.id: member};
        final previous = roster[player.id];
        if (!isNew && previous == null) {
          throw const FixedPartnerUnavailableException();
        }
        _validateNames(snapshot, [player]);
        final updates = {player.id: player};

        for (final mixed in [false, true]) {
          String? partnerId(Player? member) =>
              mixed ? member?.mixedPartnerId : member?.sameGenderPartnerId;
          Player withPartner(Player member, String? id) => mixed
              ? member.copyWith(mixedPartnerId: id)
              : member.copyWith(sameGenderPartnerId: id);

          final targetId = partnerId(player);
          if (targetId != null) {
            final target = roster[targetId];
            if (target == null ||
                target.id == player.id ||
                (target.gender != player.gender) != mixed ||
                (partnerId(target) != null && partnerId(target) != player.id)) {
              throw const FixedPartnerUnavailableException();
            }
            updates[target.id] =
                withPartner(updates[target.id] ?? target, player.id);
          }
          for (final member in snapshot) {
            if (member.id != player.id &&
                member.id != targetId &&
                partnerId(member) == player.id) {
              updates[member.id] =
                  withPartner(updates[member.id] ?? member, null);
            }
          }
        }
        await repository.addAll(updates.values.toList());
        await _refresh();
      });

  Future<T> _writeNames<T>(Future<T> Function() action) {
    final write = _pendingNameWrite.then((_) => action());
    _pendingNameWrite =
        write.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return write;
  }

  void _validateNames(List<Player> snapshot, List<Player> updates) {
    final previousKeys = {
      for (final player in snapshot)
        player.id: (player.name.trim(), player.gender)
    };
    final nextKeys = {
      ...previousKeys,
      for (final player in updates)
        player.id: (player.name.trim(), player.gender),
    };
    final counts = <(String, Gender), int>{};
    for (final key in nextKeys.values) {
      counts.update(key, (count) => count + 1, ifAbsent: () => 1);
    }
    for (final player in updates) {
      final current = nextKeys[player.id]!;
      // Allow unrelated edits to legacy duplicates.
      if (current != previousKeys[player.id] && counts[current]! > 1) {
        throw const DuplicatePlayerNameException();
      }
    }
  }

  Future<int> setActiveBulk(List<String> ids, bool isActive) =>
      _writeNames(() async {
        final uniqueIds = ids.toSet();
        int updated = 0;
        final playersToUpdate = <Player>[];
        for (final player in await repository.getAll()) {
          if (!uniqueIds.contains(player.id) || player.isActive == isActive) {
            continue;
          }
          playersToUpdate.add(player.copyWith(isActive: isActive));
          updated++;
        }
        await repository.updateAll(playersToUpdate);
        await _refresh();
        return updated;
      });

  /// 画像から読んだ参加表のとおりに参加を設定する。[newAliases] は、
  /// 参加表の名前をメンバーに結びつけたもの（次から自動で見つかるよう、
  /// そのメンバーの「参加表での名前」に足す）。参加にした人数を返す。
  Future<int> applyImageAttendance({
    required Set<String> attendingIds,
    required bool deactivateOthers,
    Map<String, String> newAliases = const {},
  }) =>
      _writeNames(() async {
        final updates = <Player>[];
        for (final player in await repository.getAll()) {
          final alias = newAliases[player.id]?.trim();
          final aliases = alias == null ||
                  alias.isEmpty ||
                  alias == player.name ||
                  player.aliases.contains(alias)
              ? player.aliases
              : [...player.aliases, alias];
          final isActive = attendingIds.contains(player.id) ||
              !deactivateOthers && player.isActive;
          if (isActive == player.isActive && aliases == player.aliases) {
            continue;
          }
          updates.add(player.copyWith(isActive: isActive, aliases: aliases));
        }
        await repository.updateAll(updates);
        await _refresh();
        return attendingIds.length;
      });

  /// 練習の準備（参加・固定ペア・夫婦・新しく来る人）をまとめて当てはめる。
  /// 当てはめた結果を返す。
  Future<PracticePrepPlan> applyPracticePrep(
    PracticePrep prep, {
    required bool deactivateOthers,
  }) =>
      _writeNames(() async {
        final snapshot = await repository.getAll();
        final plan = prep.plan(snapshot);
        final next = plan.finalRoster(deactivateOthers: deactivateOthers);
        _validateNames(snapshot, plan.added);
        await repository.addAll(next);
        await _refresh();
        return plan;
      });

  Future<void> removePlayer(String id) => _writeNames(() async {
        await repository.remove(id);
        await _refresh();
      });

  Future<int> removePlayersBulk(List<String> ids) => _writeNames(() async {
        final uniqueIds = ids.toSet();
        await repository.removeAll(uniqueIds.toList());
        await _refresh();
        return uniqueIds.length;
      });

  Future<void> _updatePlayers(List<Player> updatedList) async {
    await repository.updateAll(updatedList);
    await _refresh();
  }

  Future<void> linkPartner(String playerId, String partnerId) =>
      _writeNames(() async {
        final player = _players.firstWhereOrNull((p) => p.id == playerId);
        final partner = _players.firstWhereOrNull((p) => p.id == partnerId);
        if (player == null || partner == null) return;

        final List<Player> targets = [];
        final oldPartnerA =
            _players.firstWhereOrNull((p) => p.excludedPartnerId == player.id);
        if (oldPartnerA != null && oldPartnerA.id != partnerId) {
          targets.add(oldPartnerA.copyWith(excludedPartnerId: null));
        }
        final oldPartnerB =
            _players.firstWhereOrNull((p) => p.excludedPartnerId == partner.id);
        if (oldPartnerB != null && oldPartnerB.id != playerId) {
          targets.add(oldPartnerB.copyWith(excludedPartnerId: null));
        }

        targets.add(player.copyWith(excludedPartnerId: partner.id));
        targets.add(partner.copyWith(excludedPartnerId: player.id));

        await _updatePlayers(targets);
      });

  Future<void> unlinkPartner(String playerId) => _writeNames(() async {
        final player = _players.firstWhereOrNull((p) => p.id == playerId);
        if (player == null) return;

        final List<Player> targets = [player.copyWith(excludedPartnerId: null)];
        final partner =
            _players.firstWhereOrNull((p) => p.id == player.excludedPartnerId);
        if (partner != null) {
          targets.add(partner.copyWith(excludedPartnerId: null));
        }

        await _updatePlayers(targets);
      });

  // --- Import / Export ---

  Future<void> exportPlayersToClipboard() async {
    final snapshot = await repository.getAll();
    await _exchangeService.exportToClipboard(snapshot);
  }

  Future<String> importPlayersFromClipboard() async {
    final imported = await _exchangeService.importFromClipboard();
    if (imported == null) return '読み込めませんでした';
    return _applyImportedList(imported);
  }

  Future<void> exportPlayersToFile(String format) async {
    final snapshot = await repository.getAll();
    await _exchangeService.exportToFile(snapshot, format);
  }

  Future<String> importPlayersFromFile() async {
    final imported = await _exchangeService.importFromFile();
    if (imported == null) return 'ファイルが選択されなかったか、読み込めませんでした';
    return _applyImportedList(imported);
  }

  Future<String> _applyImportedList(List<Player> list) => _writeNames(() async {
        final snapshot = await repository.getAll();
        final existingIds = snapshot.map((p) => p.id).toSet();
        final playersToUpsert = <Player>[];
        int count = 0;
        int skipCount = 0;

        for (final player in list) {
          if (existingIds.contains(player.id)) {
            playersToUpsert.add(player);
            count++;
            continue;
          }
          if (snapshot.contains(player) || playersToUpsert.contains(player)) {
            skipCount++;
            continue;
          }
          playersToUpsert.add(player);
          existingIds.add(player.id);
          count++;
        }

        try {
          _validateNames(snapshot, playersToUpsert);
        } on DuplicatePlayerNameException {
          return DuplicatePlayerNameException.message;
        }

        if (playersToUpsert.isNotEmpty) {
          await repository.addAll(playersToUpsert);
        }

        final upsertById = {
          for (final player in playersToUpsert) player.id: player
        };
        final nextPlayers = [
          for (final player in snapshot) upsertById.remove(player.id) ?? player,
          ...upsertById.values,
        ];
        await _publishPlayers(nextPlayers);

        String msg = '$count名のメンバーを読み込みました';
        if (skipCount > 0) msg += ' ($skipCount名は重複のためスキップ)';
        return msg;
      });
}
