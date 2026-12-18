import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/services/practice_prep.dart';

Player member(String id, String name, Gender gender,
        {String yomigana = '',
        List<String> aliases = const [],
        bool isActive = true,
        String? mixedPartnerId,
        String? excludedPartnerId}) =>
    Player(
      id: id,
      name: name,
      yomigana: yomigana,
      gender: gender,
      aliases: aliases,
      isActive: isActive,
      mixedPartnerId: mixedPartnerId,
      excludedPartnerId: excludedPartnerId,
    );

void main() {
  // 名前は架空のもの。
  final players = [
    member('kenta', '山本 健太', Gender.male, yomigana: 'やまもと けんた'),
    member('nana', '山本 花', Gender.female, yomigana: 'やまもと はな'),
    member('kazu', '西川 和也', Gender.male, yomigana: 'にしかわ かずや'),
    member('saki', '西川 美咲', Gender.female, yomigana: 'にしかわ みさき'),
    member('tomo', 'とも', Gender.male, yomigana: 'とも', aliases: ['とも（相田）']),
    member('ryo', '大森 亮', Gender.male, yomigana: 'おおもり りょう', isActive: true),
  ];

  group('読む', () {
    test('項目ごとに、名前・ペア・新しく来る人を読む', () {
      final prep = PracticePrep.parse('''
練習準備
参加: 山本 健太、山本 花, 西川和也
固定ペア: 山本 健太 + 山本 花
夫婦: 西川 和也 ＋ 西川 美咲
新しく登録: 高橋 花子（たかはし はなこ・女性）
''')!;
      expect(prep.attending, ['山本 健太', '山本 花', '西川和也']);
      expect(prep.fixedPairs, [('山本 健太', '山本 花')]);
      expect(prep.couples, [('西川 和也', '西川 美咲')]);
      expect(prep.newMembers.single.name, '高橋 花子');
      expect(prep.newMembers.single.yomigana, 'たかはし はなこ');
      expect(prep.newMembers.single.gender, Gender.female);
    });

    test('項目の下に1行ずつ並べた書き方や、見出しの記号も読む', () {
      final prep = PracticePrep.parse('''
**参加**:
- 山本 健太
- 西川 美咲
同時出場制限：
1. 西川 和也 & 西川 美咲
''')!;
      expect(prep.attending, ['山本 健太', '西川 美咲']);
      expect(prep.couples, [('西川 和也', '西川 美咲')]);
    });

    test('項目が1つもなければ読まない', () {
      expect(PracticePrep.parse('今日はよろしくお願いします'), isNull);
    });
  });

  group('当てはめる', () {
    test('名前の空白・別名・よみがなの違いがあっても、当てはめる', () {
      final plan = PracticePrep.parse('参加: 山本健太、とも（相田）、にしかわみさき')!.plan(players);
      expect(plan.attendingIds, {'kenta', 'tomo', 'saki'});
      expect(plan.unknownNames, isEmpty);
    });

    test('書いていない人は不参加にでき、しないこともできる', () {
      final plan = PracticePrep.parse('参加: 山本 健太')!.plan(players);
      final off = plan.finalRoster(deactivateOthers: true);
      expect(off.where((p) => p.isActive).map((p) => p.id), ['kenta']);
      final keep = plan.finalRoster(deactivateOthers: false);
      expect(keep.where((p) => p.isActive), hasLength(players.length));
    });

    test('「参加」を書いていなければ、参加・不参加は変えない', () {
      final plan = PracticePrep.parse('夫婦: 西川 和也 + 西川 美咲')!.plan(players);
      expect(plan.changesAttendance, isFalse);
      expect(plan.finalRoster(deactivateOthers: true).every((p) => p.isActive),
          isTrue);
    });

    test('固定ペアは性別から混合か同性かを決め、前の相手は外す', () {
      final roster = [
        ...players.where((p) => p.id != 'kazu' && p.id != 'saki'),
        member('kazu', '西川 和也', Gender.male, mixedPartnerId: 'saki'),
        member('saki', '西川 美咲', Gender.female, mixedPartnerId: 'kazu'),
      ];
      final plan = PracticePrep.parse('''
固定ペア: 西川 和也 + 山本 花
固定ペア: 山本 健太 + 大森 亮
''')!.plan(roster);
      final after = plan.roster;
      expect(after['kazu']!.mixedPartnerId, 'nana');
      expect(after['nana']!.mixedPartnerId, 'kazu');
      expect(after['saki']!.mixedPartnerId, isNull);
      expect(after['kenta']!.sameGenderPartnerId, 'ryo');
      expect(after['ryo']!.sameGenderPartnerId, 'kenta');
    });

    test('夫婦は同時出場制限にする', () {
      final plan = PracticePrep.parse('夫婦: 西川 和也 + 西川 美咲')!.plan(players);
      expect(plan.roster['kazu']!.excludedPartnerId, 'saki');
      expect(plan.roster['saki']!.excludedPartnerId, 'kazu');
    });

    test('新しく来る人を登録して参加にし、ペアにも使える', () {
      final plan = PracticePrep.parse('''
参加: 山本 健太
新しく登録: 高橋 花子（たかはし はなこ・女性）
固定ペア: 山本 健太 + 高橋 花子
''')!.plan(players, newId: () => 'hana');
      expect(plan.added.single.name, '高橋 花子');
      expect(plan.attendingIds, {'kenta', 'hana'});
      expect(plan.roster['kenta']!.mixedPartnerId, 'hana');
    });

    test('性別やよみがながない人、もういる人は登録せず、知らない名前は伝える', () {
      final plan = PracticePrep.parse('''
参加: 山本 健太、佐藤 一郎
新しく登録: 高橋 花子（たかはし はなこ）、山本 健太（やまもと けんた・男性）
''')!.plan(players);
      expect(plan.added, isEmpty);
      expect(plan.problems, hasLength(2));
      expect(plan.unknownNames, ['佐藤 一郎']);
    });
  });
}
