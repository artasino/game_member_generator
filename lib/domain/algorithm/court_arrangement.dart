import 'dart:math';

import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player_with_stats.dart';
import 'automatic_match_constraints.dart';

typedef _CourtSlot = ({List<PlayerWithStats> roster, int index});

/// 出場者をコート順に振り分け、必要な固定ペアを同じ面に集める。
abstract final class CourtArrangement {
  // FDだけが種目別の必要人数に含まれない残りの選手を使う。
  static List<List<PlayerWithStats>> distribute(
      List<MatchType> types,
      List<PlayerWithStats> men,
      List<PlayerWithStats> women,
      int requiredMen,
      int requiredWomen) {
    var maleOffset = 0;
    var femaleOffset = 0;
    var flexOffset = 0;
    late final flex = [...men.skip(requiredMen), ...women.skip(requiredWomen)]
      ..shuffle(Random(42));
    final rosters = <List<PlayerWithStats>>[];
    for (final type in types) {
      if (type == MatchType.fixedDoubles) {
        rosters.add(flex.sublist(flexOffset, flexOffset + 4));
        flexOffset += 4;
      } else {
        rosters.add([
          for (var i = 0; i < type.requiredMaleCount; i++) men[maleOffset + i],
          for (var i = 0; i < type.requiredFemaleCount; i++)
            women[femaleOffset + i],
        ]);
        maleOffset += type.requiredMaleCount;
        femaleOffset += type.requiredFemaleCount;
      }
    }
    return rosters;
  }

  // 種目ごとに固定ペアを調整し、元のコート順に戻す。
  static void arrangeFixedPairs(
    List<MatchType> types,
    List<List<PlayerWithStats>> rosters, [
    Set<String> preferredMixedIds = const {},
  ]) {
    final byType = <MatchType, List<List<PlayerWithStats>>>{};
    for (var i = 0; i < types.length; i++) {
      (byType[types[i]] ??= []).add(rosters[i]);
    }
    _bringSelectedPartnersIntoMixed(byType, preferredMixedIds);
    final arranged = {
      for (final entry in byType.entries)
        entry.key: _keepFixedPairsOnSameCourt(entry.key, entry.value).iterator,
    };
    for (var i = 0; i < types.length; i++) {
      final courts = arranged[types[i]]!..moveNext();
      rosters[i] = courts.current;
    }
  }

  static void _bringSelectedPartnersIntoMixed(
    Map<MatchType, List<List<PlayerWithStats>>> courtsByType, [
    Set<String> preferredMixedIds = const {},
  ]) {
    const mixedType = MatchType.mixedDoubles;
    final mixedCourts = courtsByType[mixedType];
    if (mixedCourts == null || courtsByType.length == 1) return;
    final mixedPlayers = {
      for (final roster in mixedCourts)
        for (final player in roster) player.id: player,
    };
    if (preferredMixedIds.isEmpty &&
        mixedPlayers.values.every((p) => p.player.mixedPartnerId == null)) {
      return;
    }

    final positions = <String, _CourtSlot>{
      for (final courts in courtsByType.values)
        for (final roster in courts)
          for (var index = 0; index < roster.length; index++)
            roster[index].id: (roster: roster, index: index),
    };
    final lockedIds = <String>{};
    final incoming = <_CourtSlot>[];

    void reservePair(PlayerWithStats player) {
      if (lockedIds.length >= mixedCourts.length * 4 ||
          lockedIds.contains(player.id)) {
        return;
      }
      final partnerSlot = positions[player.player.mixedPartnerId];
      if (partnerSlot == null) return;
      final partner = partnerSlot.roster[partnerSlot.index];
      if (!isFixedPair(player, partner, mixedType)) return;

      lockedIds.addAll([player.id, partner.id]);
      if (!mixedPlayers.containsKey(player.id)) {
        incoming.add(positions[player.id]!);
      }
      if (!mixedPlayers.containsKey(partner.id)) incoming.add(partnerSlot);
    }

    // Explicitly requested pairs take precedence after a rest-to-play swap.
    for (final id in preferredMixedIds) {
      final slot = positions[id];
      if (slot == null) continue;
      final player = slot.roster[slot.index];
      if (preferredMixedIds.contains(player.player.mixedPartnerId)) {
        reservePair(player);
      }
    }
    // Reserve all pairs already in mixed doubles before adding split pairs.
    for (final player in mixedPlayers.values) {
      if (mixedPlayers.containsKey(player.player.mixedPartnerId)) {
        reservePair(player);
      }
    }
    for (final player in mixedPlayers.values) {
      reservePair(player);
    }
    if (incoming.isEmpty) return;

    final replaceable = <Gender, List<_CourtSlot>>{};
    for (final player in mixedPlayers.values) {
      if (!lockedIds.contains(player.id)) {
        (replaceable[player.player.gender] ??= []).add(positions[player.id]!);
      }
    }
    // An admitted pair reserves one slot per gender. Replace only unlocked
    // players of that gender so each court's capacity and composition hold.
    for (final outside in incoming) {
      final partner = outside.roster[outside.index];
      final inside = replaceable[partner.player.gender]!.removeLast();
      outside.roster[outside.index] = inside.roster[inside.index];
      inside.roster[inside.index] = partner;
    }
  }

  static bool isFixedPair(
          PlayerWithStats a, PlayerWithStats b, MatchType type) =>
      AutomaticMatchConstraints.isFixedPair(a.player, b.player, type);

  static List<List<PlayerWithStats>> _keepFixedPairsOnSameCourt(
    MatchType type,
    List<List<PlayerWithStats>> courts,
  ) {
    if (courts.length < 2 || type == MatchType.fixedDoubles) return courts;
    final positions = {
      for (var i = 0; i < courts.length; i++)
        for (final player in courts[i]) player.id: (player, i),
    };
    final pairs = <(PlayerWithStats, PlayerWithStats, int)>[];
    final pairedIds = <String>{};
    var needsRepair = false;
    for (final (player, court) in positions.values) {
      if (pairedIds.contains(player.id)) continue;
      final target = positions[
          AutomaticMatchConstraints.fixedPartnerId(player.player, type)];
      if (target == null || !isFixedPair(player, target.$1, type)) continue;
      final (partner, partnerCourt) = target;
      needsRepair |= court != partnerCourt;
      pairs.add((player, partner, court));
      pairedIds.addAll([player.id, partner.id]);
    }
    if (!needsRepair) return courts;

    // Keep each forced pair together while preserving the roster for this type.
    final repaired = List.generate(courts.length, (_) => <PlayerWithStats>[]);
    for (final (a, b, preferredCourt) in pairs) {
      final court = repaired[preferredCourt].length < 4
          ? repaired[preferredCourt]
          : repaired.firstWhere((court) => court.length < 4);
      court.addAll([a, b]);
    }
    final free = positions.values
        .map((entry) => entry.$1)
        .where((player) => !pairedIds.contains(player.id));
    if (type == MatchType.mixedDoubles) {
      final males = free
          .where((p) => MatchType.maleDoubles.isAppropriateFor(p.player.gender))
          .iterator;
      final females = free
          .where(
              (p) => MatchType.femaleDoubles.isAppropriateFor(p.player.gender))
          .iterator;
      for (final court in repaired) {
        while (court.length < 4) {
          males.moveNext();
          females.moveNext();
          court.addAll([males.current, females.current]);
        }
        // The evaluator expects the two men before the two women.
        court.sort(
            (a, b) => a.player.gender.index.compareTo(b.player.gender.index));
      }
    } else {
      final remaining = free.iterator;
      for (final court in repaired) {
        while (court.length < 4) {
          remaining.moveNext();
          court.add(remaining.current);
        }
      }
    }
    return repaired;
  }
}
