import 'dart:math';

import '../entities/gender.dart';
import '../entities/match_type.dart';
import '../entities/player.dart';
import '../entities/session.dart';

/// 過去の各回の参加状態・制限から、個人ごとの出場機会を積算する。
class ParticipationTargets {
  final partnerOpportunities = <String, Map<String, int>>{};
  final appearances = <String, int>{};
  final mixed = <String, double>{};

  void add(Session round, Iterable<Player> resting) {
    final playing = <String, Player>{};
    final regular = <String, Player>{};
    final byType = <MatchType, Map<String, Player>>{};
    var mixedSlots = 0;
    for (final game in round.games) {
      if (game.type == MatchType.mixedDoubles) mixedSlots += 2;
      for (final team in [game.teamA, game.teamB]) {
        for (final player in [team.player1, team.player2]) {
          playing[player.id] = player;
          if (game.type != MatchType.fixedDoubles) {
            regular[player.id] = player;
            (byType[game.type] ??= {})[player.id] = player;
          }
        }
      }
    }
    for (final entry in byType.entries) {
      _addPartnerOpportunities(entry.key, entry.value);
    }
    _addMixed(regular, mixedSlots);
    final eligible = {
      ...playing,
      for (final p in resting)
        if (!p.isMustRest && !p.isEarlyDeparture) p.id: p,
    };
    final paired = <String>{};
    final cross = <String>{};
    for (final p in eligible.values) {
      final partner = eligible[p.excludedPartnerId];
      if (partner == null ||
          partner.id == p.id ||
          partner.excludedPartnerId != p.id) {
        continue;
      }
      // 手動交代で同時に出た回は上限を適用しない。
      if (playing.containsKey(p.id) && playing.containsKey(partner.id)) {
        continue;
      }
      paired.add(p.id);
      if (p.gender != partner.gender) cross.add(p.id);
    }
    eligible.removeWhere((id, _) =>
        round.childcarePlayerIds.contains(id) &&
        !paired.contains(id) &&
        !playing.containsKey(id));
    if (eligible.isEmpty) return;

    final all = eligible.keys.toList();
    final slots = playing.length.toDouble();
    final shares = _divide(all, slots, paired);
    // FDの枠は自由に配分できる。指定種目の必要人数に届かない場合だけ補正する。
    for (final gender in Gender.values) {
      final required = regular.values.where((p) => p.gender == gender).length;
      final group = all.where((id) => eligible[id]!.gender == gender).toList();
      final allocated = group.fold<double>(0, (sum, id) => sum + shares[id]!);
      if (allocated + 1e-9 >= required) continue;
      final others = all.where((id) => eligible[id]!.gender != gender).toList();
      final same = paired.difference(cross);
      shares.addAll(_divide(group, required.toDouble(), same));
      shares.addAll(_divide(others, slots - required, same));
      if (cross.isNotEmpty) {
        final id = cross.first;
        if (shares[id]! + shares[eligible[id]!.excludedPartnerId]! > 1) {
          _splitSharedSlots(
              shares, group, others, required, slots - required, same, cross);
        }
      }
      break;
    }
    for (final entry in shares.entries) {
      appearances[entry.key] =
          (appearances[entry.key] ?? 0) + (1000 * entry.value).round();
    }
  }

  // 同じ種目に実際に出た人のうち、コートをまたいで組めた相手を数える。
  void _addPartnerOpportunities(MatchType type, Map<String, Player> group) {
    final mixed = type == MatchType.mixedDoubles;
    String? fixed(Player p) => mixed ? p.mixedPartnerId : p.sameGenderPartnerId;
    final free = group.values.where((p) {
      final other = group[fixed(p)];
      return other == null || fixed(other) != p.id;
    }).toList();
    for (final a in free) {
      final counts = partnerOpportunities[a.id] ??= {};
      for (final b in free) {
        if (a.id == b.id || (a.gender != b.gender) != mixed) continue;
        counts[b.id] = (counts[b.id] ?? 0) + 1;
      }
    }
  }

  /// 同一グループ内の相互制限は各0.5まで。余りは他の選手に配る。
  Map<String, double> _divide(
      List<String> ids, double slots, Set<String> paired) {
    if (ids.isEmpty) return {};
    final capped =
        slots > ids.length / 2 ? ids.where(paired.contains).length : 0;
    final share = capped == ids.length
        ? 0.5
        : (slots - capped / 2) / (ids.length - capped);
    return {
      for (final id in ids) id: capped > 0 && paired.contains(id) ? 0.5 : share
    };
  }

  /// 男女をまたぐ制限ペアの合計が1を超える場合、両側の残り枠を満たせる範囲で折半する。
  void _splitSharedSlots(
      Map<String, double> shares,
      List<String> a,
      List<String> b,
      int slotsA,
      double slotsB,
      Set<String> same,
      Set<String> cross) {
    final count = cross.length ~/ 2;
    final freeA = a.where((id) => !cross.contains(id)).toList();
    final freeB = b.where((id) => !cross.contains(id)).toList();
    double capacity(List<String> ids) =>
        ids.length - ids.where(same.contains).length / 2;
    final minimum = max(count - slotsB, slotsA - capacity(freeA));
    final maximum = min(slotsA.toDouble(), count - slotsB + capacity(freeB));
    final assigned = (count / 2).clamp(minimum, maximum);
    for (final id in cross) {
      shares[id] = a.contains(id) ? assigned / count : 1 - assigned / count;
    }
    shares.addAll(_divide(freeA, slotsA - assigned, same));
    shares.addAll(_divide(freeB, slotsB - count + assigned, same));
  }

  /// 双方が通常種目に出た混合固定ペアには同じ期待値を与え、残りの枠を配分する。
  void _addMixed(Map<String, Player> regular, int slots) {
    final fixed = regular.values
        .where((p) {
          final partner = regular[p.mixedPartnerId];
          return partner != null &&
              partner.gender != p.gender &&
              partner.mixedPartnerId == p.id;
        })
        .map((p) => p.id)
        .toSet();
    final pairs = fixed.length ~/ 2;
    final men = regular.values.where((p) => p.gender == Gender.male).length;
    final women = regular.length - men;
    final shared = pairs == 0
        ? 0.0
        : ((slots / men + slots / women) / 2).clamp(
            max(0, slots - (min(men, women) - pairs)) / pairs,
            min(1.0, slots / pairs));
    for (final p in regular.values) {
      final count = p.gender == Gender.male ? men : women;
      final share = fixed.contains(p.id)
          ? shared
          : (slots - shared * pairs) / (count - pairs);
      mixed[p.id] = (mixed[p.id] ?? 0) + share;
    }
  }
}
