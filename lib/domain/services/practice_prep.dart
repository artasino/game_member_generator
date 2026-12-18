import '../entities/gender.dart';
import '../entities/player.dart';
import 'attendance_image_matcher.dart';

/// 新しく来る人。
class PrepNewMember {
  final String name;
  final String yomigana;

  /// 書いていなければ null（登録できない）。
  final Gender? gender;

  const PrepNewMember(this.name, this.yomigana, this.gender);
}

/// 練習の準備。人にも AI にも書けるように、次のような文から読む。
///
/// ```text
/// 練習準備
/// 参加: 佐藤、山本 健太、西川美咲
/// 固定ペア: 山本 健太 + 山本 花
/// 夫婦: 西川美咲 + 西川和也
/// 新しく登録: 山田 花子（やまだ はなこ・女性）
/// ```
///
/// 名前は「、」「,」か改行で区切る。項目の下に「- 名前」と1行ずつ並べてもよい。
class PracticePrep {
  final List<String> attending;
  final List<(String, String)> fixedPairs;
  final List<(String, String)> couples;
  final List<PrepNewMember> newMembers;

  const PracticePrep({
    this.attending = const [],
    this.fixedPairs = const [],
    this.couples = const [],
    this.newMembers = const [],
  });

  bool get isEmpty =>
      attending.isEmpty &&
      fixedPairs.isEmpty &&
      couples.isEmpty &&
      newMembers.isEmpty;

  static final _header = RegExp(
      r'^\s*[#＃*\s]*(参加者|参加|固定ペア|夫婦|同時出場制限|新しく登録|新規登録|新規)[*\s]*(?:[(（].*?[)）])?[*\s]*[:：][*\s]*(.*)$');

  /// 文から読む。準備の項目が1つもなければ null。
  static PracticePrep? parse(String text) {
    final attending = <String>[];
    final fixedPairs = <(String, String)>[];
    final couples = <(String, String)>[];
    final newMembers = <PrepNewMember>[];
    String? section;
    var found = false;

    void addItem(String raw) {
      final item =
          raw.replaceFirst(RegExp(r'^\s*(?:[-・*•●]|\d+[.)．])\s*'), '').trim();
      if (item.isEmpty) return;
      switch (section) {
        case '参加' || '参加者':
          attending.addAll(_names(item));
        case '固定ペア':
          final pair = _pair(item);
          if (pair != null) fixedPairs.add(pair);
        case '夫婦' || '同時出場制限':
          final pair = _pair(item);
          if (pair != null) couples.add(pair);
        case '新しく登録' || '新規登録' || '新規':
          for (final part in item.split(RegExp(r'[、,，](?![^（(]*[)）])'))) {
            final member = _newMember(part);
            if (member != null) newMembers.add(member);
          }
      }
    }

    for (final line in text.split(RegExp(r'\r?\n'))) {
      final header = _header.firstMatch(line);
      if (header != null) {
        section = header.group(1);
        found = true;
        addItem(header.group(2)!);
        continue;
      }
      if (section == null) continue;
      addItem(line);
    }
    if (!found) return null;
    return PracticePrep(
      attending: attending,
      fixedPairs: fixedPairs,
      couples: couples,
      newMembers: newMembers,
    );
  }

  static List<String> _names(String text) => [
        for (final name in text.split(RegExp(r'[、,，]')))
          if (name.trim().isNotEmpty) name.trim(),
      ];

  static (String, String)? _pair(String text) {
    final parts = text.split(RegExp(r'\s*[+＋&＆/／↔]\s*'));
    if (parts.length != 2) return null;
    final a = parts[0].trim();
    final b = parts[1].trim();
    if (a.isEmpty || b.isEmpty) return null;
    return (a, b);
  }

  /// 「山田 花子（やまだ はなこ・女性）」を読む。
  static PrepNewMember? _newMember(String text) {
    final match =
        RegExp(r'^\s*(.+?)\s*[(（](.*?)[)）]?\s*$').firstMatch(text.trim());
    final name = (match?.group(1) ?? text).trim();
    if (name.isEmpty) return null;
    var yomigana = '';
    Gender? gender;
    for (final part in (match?.group(2) ?? '').split(RegExp(r'[・、,，/／]'))) {
      final value = part.trim();
      if (RegExp(r'^(女性|女|female|f)$', caseSensitive: false).hasMatch(value)) {
        gender = Gender.female;
      } else if (RegExp(r'^(男性|男|male|m)$', caseSensitive: false)
          .hasMatch(value)) {
        gender = Gender.male;
      } else if (value.isNotEmpty) {
        yomigana = value;
      }
    }
    return PrepNewMember(name, yomigana, gender);
  }

  /// [players] に当てはめた結果を作る。新しく登録する人の ID は [newId] で作る。
  PracticePrepPlan plan(List<Player> players, {String Function()? newId}) {
    var counter = 0;
    final makeId =
        newId ?? () => '${DateTime.now().microsecondsSinceEpoch}_${counter++}';
    final roster = <String, Player>{for (final p in players) p.id: p};
    final problems = <String>[];

    final added = <Player>[];
    for (final member in newMembers) {
      if (member.gender == null) {
        problems.add('${member.name}：性別がないので登録しません');
        continue;
      }
      if (member.yomigana.isEmpty) {
        problems.add('${member.name}：よみがながないので登録しません');
        continue;
      }
      final existing = _find(member.name, roster.values);
      if (existing != null) {
        problems.add('${member.name}：もう登録されているので、登録しません');
        continue;
      }
      final player = Player(
        id: makeId(),
        name: member.name,
        yomigana: member.yomigana,
        gender: member.gender!,
      );
      roster[player.id] = player;
      added.add(player);
    }

    final unknown = <String>[];
    Player? resolve(String name) {
      final player = _find(name, roster.values);
      if (player == null && !unknown.contains(name)) unknown.add(name);
      return player;
    }

    final attendingIds = <String>{
      for (final name in attending)
        if (resolve(name) case final player?) player.id,
      for (final player in added) player.id,
    };

    final pairs = <(Player, Player)>[];
    for (final (a, b) in fixedPairs) {
      final first = resolve(a);
      final second = resolve(b);
      if (first == null || second == null) continue;
      if (first.id == second.id) continue;
      final mixed = first.gender != second.gender;
      _link(roster, first.id, second.id, (p) {
        return mixed ? p.mixedPartnerId : p.sameGenderPartnerId;
      }, (p, id) {
        return mixed
            ? p.copyWith(mixedPartnerId: id)
            : p.copyWith(sameGenderPartnerId: id);
      });
      pairs.add((first, second));
    }

    final linkedCouples = <(Player, Player)>[];
    for (final (a, b) in couples) {
      final first = resolve(a);
      final second = resolve(b);
      if (first == null || second == null) continue;
      if (first.id == second.id) continue;
      _link(roster, first.id, second.id, (p) => p.excludedPartnerId,
          (p, id) => p.copyWith(excludedPartnerId: id));
      linkedCouples.add((first, second));
    }

    return PracticePrepPlan(
      changesAttendance: attending.isNotEmpty,
      roster: roster,
      added: added,
      attendingIds: attendingIds,
      fixedPairs: pairs,
      couples: linkedCouples,
      unknownNames: unknown,
      problems: problems,
    );
  }

  /// 2人を互いの相手にし、それぞれの前の相手は外す。
  static void _link(
    Map<String, Player> roster,
    String a,
    String b,
    String? Function(Player) partnerOf,
    Player Function(Player, String?) withPartner,
  ) {
    for (final id in [a, b]) {
      final previous = partnerOf(roster[id]!);
      if (previous != null && previous != a && previous != b) {
        final old = roster[previous];
        if (old != null && partnerOf(old) == id) {
          roster[previous] = withPartner(old, null);
        }
      }
    }
    roster[a] = withPartner(roster[a]!, b);
    roster[b] = withPartner(roster[b]!, a);
  }

  /// 登録名・よみがな・別名が、空白などの違いを除いて同じ人。
  static Player? _find(String name, Iterable<Player> players) {
    final key = AttendanceImageMatcher.normalize(name);
    if (key.isEmpty) return null;
    for (final match in [
      (Player p) => AttendanceImageMatcher.normalize(p.name) == key,
      (Player p) =>
          p.aliases.any((a) => AttendanceImageMatcher.normalize(a) == key),
      (Player p) => AttendanceImageMatcher.normalize(p.yomigana) == key,
    ]) {
      final found = players.where(match).toList();
      if (found.length == 1) return found.first;
    }
    return null;
  }
}

/// 準備を当てはめた結果。
class PracticePrepPlan {
  /// 当てはめたあとの全員（参加・不参加はまだ変えていない）。
  final Map<String, Player> roster;
  final List<Player> added;
  final Set<String> attendingIds;
  final List<(Player, Player)> fixedPairs;
  final List<(Player, Player)> couples;

  /// 誰にも当たらなかった名前。
  final List<String> unknownNames;

  /// 登録しなかった人など、伝えること。
  final List<String> problems;

  /// 「参加」が書いてあれば、参加・不参加を変える。書いていなければ、
  /// 新しく登録した人を参加にするだけで、ほかの人はそのまま。
  final bool changesAttendance;

  const PracticePrepPlan({
    required this.changesAttendance,
    required this.roster,
    required this.added,
    required this.attendingIds,
    required this.fixedPairs,
    required this.couples,
    required this.unknownNames,
    required this.problems,
  });

  /// 参加・不参加まで当てはめた全員。
  List<Player> finalRoster({required bool deactivateOthers}) => [
        for (final player in roster.values)
          player.copyWith(
            isActive: attendingIds.contains(player.id) ||
                !(changesAttendance && deactivateOthers) && player.isActive,
          ),
      ];
}
