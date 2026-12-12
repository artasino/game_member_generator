import 'package:equatable/equatable.dart';

import 'gender.dart';

/// プレイヤーの情報を保持するクラス
class Player extends Equatable {
  static const Object _unchanged = Object();

  final String id;
  final String name;
  final String yomigana;
  final Gender gender;
  final bool isActive;
  final bool isMustRest;
  final bool isEarlyDeparture;
  final int? lateArrivalRound;
  final String? mixedPartnerId;
  final String? sameGenderPartnerId;

  /// the flag for excluded partner(they can't be in session together, e.g. for childcare)
  final String? excludedPartnerId;

  /// 参加表（LINE などの出欠一覧）での名前。画像から参加を設定するとき、
  /// 表示名・よみがなと合わせて照らし合わせる。
  final List<String> aliases;

  const Player({
    required this.id,
    required this.name,
    required this.yomigana,
    required this.gender,
    this.isActive = true,
    this.isMustRest = false,
    this.isEarlyDeparture = false,
    this.lateArrivalRound,
    this.mixedPartnerId,
    this.sameGenderPartnerId,
    this.excludedPartnerId,
    this.aliases = const [],
  });

  bool hasArrivedBy(int round) => (lateArrivalRound ?? 1) <= round;

  Player copyWith({
    String? id,
    String? name,
    String? yomigana,
    Gender? gender,
    bool? isActive,
    bool? isMustRest,
    bool? isEarlyDeparture,
    Object? lateArrivalRound = _unchanged,
    Object? mixedPartnerId = _unchanged,
    Object? sameGenderPartnerId = _unchanged,
    Object? excludedPartnerId = _unchanged,
    List<String>? aliases,
  }) {
    return Player(
      id: id ?? this.id,
      name: name ?? this.name,
      yomigana: yomigana ?? this.yomigana,
      gender: gender ?? this.gender,
      isActive: isActive ?? this.isActive,
      isMustRest: isMustRest ?? this.isMustRest,
      isEarlyDeparture: isEarlyDeparture ?? this.isEarlyDeparture,
      lateArrivalRound: identical(lateArrivalRound, _unchanged)
          ? this.lateArrivalRound
          : lateArrivalRound as int?,
      sameGenderPartnerId: identical(sameGenderPartnerId, _unchanged)
          ? this.sameGenderPartnerId
          : sameGenderPartnerId as String?,
      mixedPartnerId: identical(mixedPartnerId, _unchanged)
          ? this.mixedPartnerId
          : mixedPartnerId as String?,
      excludedPartnerId: identical(excludedPartnerId, _unchanged)
          ? this.excludedPartnerId
          : excludedPartnerId as String?,
      aliases: aliases ?? this.aliases,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'yomigana': yomigana,
      'gender': gender.index,
      'isActive': isActive ? 1 : 0,
      'isMustRest': isMustRest ? 1 : 0,
      'isEarlyDeparture': isEarlyDeparture ? 1 : 0,
      'excludedPartnerId': excludedPartnerId,
      'lateArrivalRound': lateArrivalRound,
      'mixedPartnerId': mixedPartnerId,
      'sameGenderPartnerId': sameGenderPartnerId,
      // SQLite の列にもそのまま入れられるよう、改行でつないだ文字列にする。
      'aliases': aliases.join('\n'),
    };
  }

  factory Player.fromJson(Map<String, dynamic> json) {
    final genderValue = json['gender'];
    final isActiveValue = json['isActive'];
    final isMustRestValue = json['isMustRest'];
    final isEarlyDepartureValue = json['isEarlyDeparture'];

    int parseGender(dynamic value) {
      if (value is int) return value;
      if (value is String) return int.tryParse(value) ?? 0;
      return 0;
    }

    bool parseBool(dynamic value, {required bool defaultValue}) {
      if (value is bool) return value;
      if (value is int) return value == 1;
      if (value is String) {
        final normalized = value.trim().toLowerCase();
        if (normalized == '1' || normalized == 'true') return true;
        if (normalized == '0' || normalized == 'false') return false;
      }
      return defaultValue;
    }

    final parsedGenderIndex = parseGender(genderValue);
    final safeGenderIndex =
        (parsedGenderIndex >= 0 && parsedGenderIndex < Gender.values.length)
            ? parsedGenderIndex
            : 0;

    final arrivalRound = int.tryParse('${json['lateArrivalRound']}');
    return Player(
      id: json['id'],
      name: json['name'],
      yomigana: json['yomigana'] ?? '',
      gender: Gender.values[safeGenderIndex],
      isActive: parseBool(isActiveValue, defaultValue: true),
      isMustRest: parseBool(isMustRestValue, defaultValue: false),
      isEarlyDeparture: parseBool(isEarlyDepartureValue, defaultValue: false),
      excludedPartnerId: json['excludedPartnerId'],
      mixedPartnerId: json['mixedPartnerId'] as String?,
      sameGenderPartnerId: json['sameGenderPartnerId'] as String?,
      lateArrivalRound:
          arrivalRound != null && arrivalRound > 0 ? arrivalRound : null,
      aliases: parseAliases(json['aliases']),
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        gender,
        isActive,
        isMustRest,
        isEarlyDeparture,
        lateArrivalRound,
        mixedPartnerId,
        sameGenderPartnerId,
        excludedPartnerId,
        aliases,
      ];

  /// 保存された別名を読む。改行区切りの文字列でもリストでもよい。
  static List<String> parseAliases(Object? value) {
    final items = switch (value) {
      final String text => text.split('\n'),
      final List<dynamic> list => list.map((e) => '$e'),
      _ => const <String>[],
    };
    return [
      for (final item in items)
        if (item.trim().isNotEmpty) item.trim(),
    ];
  }
}
