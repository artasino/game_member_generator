import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/services/attendance_image_matcher.dart';

Player member(String name,
        {String yomigana = '', List<String> aliases = const []}) =>
    Player(
      id: name,
      name: name,
      yomigana: yomigana,
      gender: Gender.male,
      aliases: aliases,
    );

/// 参加表のスクリーンショットを、アプリと同じ2通りの読み方で読んだ結果。
List<List<List<OcrWord>>> fixture(
    [String file = 'test/fixtures/attendance_ocr_passes.json']) {
  final json = jsonDecode(File(file).readAsStringSync());
  return [
    for (final pass in json as List)
      [
        for (final line in pass as List)
          [
            for (final word in line as List)
              OcrWord.fromJson(Map<String, dynamic>.from(word as Map)),
          ],
      ],
  ];
}

void main() {
  const matcher = AttendanceImageMatcher();

  // LINE の参加一覧のスクリーンショット（参加18人）を、ブラウザの Tesseract.js
  // （日本語・英語の軽いデータ）で読んだ結果。写真の部分のゴミや、漢字の名前を
  // 「SHARE」と読むような読み違い、2行への折り返しを含む。名前は、文字を
  // 一対一で置き換えて架空のものにしてある（位置や読み違いはそのまま）。
  final attending = [
    member('光東 美'),
    member('花', aliases: ['花北沢']),
    member('直樹', aliases: ['直樹 岩翔']),
    member('平小', aliases: ['平小 林朗']),
    member('ぱけ', aliases: ['rei']),
    member('べゔご', aliases: ['ベヴゴト']),
    member('とぉご', aliases: ['とぉさ']),
    member('柳楓', aliases: ['Haruto Kato']),
    member('ろぱ', aliases: ['てぱげろぱ']),
    member('ゑぜ', aliases: ['ゑ']),
    member('春秋', aliases: ['竹梅 春秋']),
    member('るゅげぱ', aliases: ['ぱげょゐ げぱ']),
    // この人の名前は、ブラウザでは「SHARE」と読み違えた。一度「誰か選んで」で
    // 結びつけると、その読み違いも別名になる。
    member('椿菊わぱ', aliases: ['椿菊蘭葵', 'SHARE']),
    member('冬星', aliases: ['はら（冬星）']),
    member('ろご'),
    member('雲桜', aliases: ['雲桜 萌陽']),
    member('月星ぱぱ', aliases: ['月星 沢海']),
    member('月星', aliases: ['月星 雪春']),
  ];
  // 来ていない人。名前の一部が参加者と重なる人も入れる。
  final absent = [
    member('晴直'),
    member('虹霞'),
    member('椿菊', yomigana: 'だちご'),
    member('ぱぱ'),
    member('ろごも'),
    member('竹梅'),
    member('光東', yomigana: 'るゅで'),
  ];

  test('参加表のスクリーンショットから、参加した18人をちょうど見つける', () {
    final result = matcher.match(fixture(), [...absent, ...attending]);
    expect(
      result.matches.map((m) => m.player.name).toSet(),
      attending.map((p) => p.name).toSet(),
    );
    expect(result.listedCount, 18);
  });

  test('別名がなくても、表示名やよみがなが参加表の名前と同じなら見つける', () {
    final result = matcher.match(fixture(), [
      member('光東 美'),
      member('かはき', yomigana: 'ろご'),
      member('晴直'),
    ]);
    expect(result.matches.map((m) => m.player.name).toSet(), {'光東 美', 'かはき'});
  });

  test('当たらなかった名前は、写真の部分のゴミを除いて名前だけ出す', () {
    // 別名を1つも登録していない初回。参加表の18人の名前がそのまま並ぶ。
    final result = matcher.match(fixture(), [member('晴直')]);
    expect(result.matches, isEmpty);
    expect(result.unmatchedNames, [
      '光東美', '花北沢', '直樹岩翔', '平小林朗', 'rei', //
      'ベヴゴト', 'とぉさ', 'Haruto Kato', 'てぱげろぱ', 'ゑ',
      '竹梅春秋', 'ぱげょゐげぱ', 'SHARE', 'はら(冬星)', 'ろご',
      'BHRE', '月星沢海', '月星雪春',
    ]);
  });

  test('見つかった人の名前は、当たらなかった名前に出さない', () {
    final result = matcher.match(fixture(), attending.take(10).toList());
    expect(result.unmatchedNames, hasLength(8));
    expect(result.unmatchedNames, contains('竹梅春秋'));
    expect(result.unmatchedNames, isNot(contains('花北沢')));
  });

  group('短い名前', () {
    // 1行に並んだ語。字の高さは30、名前の中の語の間は4、名前の間は100空ける。
    // 当たらなかった名前は2つ以上並んだ行からしか出さないので、出すことを
    // 確かめるときは名前を2つ以上並べる。
    List<List<List<OcrWord>>> read(List<List<String>> names, {double top = 0}) {
      final words = <OcrWord>[];
      var left = 0.0;
      for (final name in names) {
        for (final text in name) {
          final width = 30.0 * text.length;
          words.add(OcrWord(text,
              confidence: 90,
              left: left,
              top: top,
              right: left + width,
              bottom: top + 30));
          left += width + 4;
        }
        left += 100;
      }
      return [
        [words]
      ];
    }

    List<String> found(AttendanceMatchResult result) =>
        result.matches.map((m) => m.player.name).toList();

    test('漢字2文字の名前は、名前の頭か終わりにあれば見つける', () {
      final result = matcher.match(
        read([
          ['山本', '健太'],
          ['中', '中', '山'],
          ['西川', '和'],
        ]),
        [member('健太'), member('中山'), member('西川')],
      );
      expect(found(result).toSet(), {'健太', '中山', '西川'});
      expect(result.unmatchedNames, isEmpty);
    });

    test('ひらがな2文字の名前は、ほかの名前の中にあっても見つけない', () {
      final result = matcher.match(
        read([
          ['み', 'ゆき'],
          ['大森'],
        ]),
        [member('ゆき')],
      );
      expect(result.matches, isEmpty);
      expect(result.unmatchedNames, ['みゆき', '大森']);
    });

    test('頭と終わりで別の人に当たるときは、どちらとも決めずに選んでもらう', () {
      final result = matcher.match(
        read([
          ['山本', '健太'],
          ['大森'],
        ]),
        [member('山本'), member('健太')],
      );
      expect(result.matches, isEmpty);
      expect(result.unmatchedNames, ['山本健太', '大森']);
    });

    test('かっこの前だけが名前なら、折り返した続きも含めてその人とする', () {
      final passes = read([
        ['と', 'も', '（', '相'],
      ]);
      passes.first.add([
        const OcrWord('原',
            confidence: 90, left: 30, top: 36, right: 60, bottom: 66),
        const OcrWord('）',
            confidence: 90, left: 64, top: 36, right: 94, bottom: 66),
      ]);
      final result = matcher.match(passes, [member('とも')]);
      expect(found(result), ['とも']);
      expect(result.unmatchedNames, isEmpty);
    });
  });

  group('背景の割合がわかるとき', () {
    // 丸い写真の下に名前が並ぶ参加一覧（架空の11人）を、ブラウザで今の
    // 読み方（日本語のデータだけ）で読んだ結果。写真の上の「GO!」「TEAM」も
    // 読んでいる。
    test('写真の上の文字を除いて、11人の名前だけを出す', () {
      final result = matcher
          .match(fixture('test/fixtures/attendance_ocr_photos.json'), []);
      expect(result.unmatchedNames, [
        'Haruto Kato', '山本健太', 'rei', 'みさき', 'Tomoya U', //
        '西川和也', 'Ken', '大森さくら', 'ゆうと', 'Yuki S',
        '高橋美咲',
      ]);
    });

    test('漢字2文字や英字の名前でも見つける', () {
      final players = [
        member('健太'),
        member('rei'),
        member('みさき'),
        member('Tomoya', aliases: ['Tomoya U']),
        member('西川'),
        member('大森', aliases: ['大森 さくら']),
        member('美咲'),
      ];
      final result = matcher.match(
          fixture('test/fixtures/attendance_ocr_photos.json'), players);
      expect(result.matches.map((m) => m.player.name).toSet(),
          players.map((p) => p.name).toSet());
    });

    OcrWord word(String text, double left, double top,
            {double plain = 0.6, double confidence = 90}) =>
        OcrWord(text,
            confidence: confidence,
            left: left,
            top: top,
            right: left + 30.0 * text.length,
            bottom: top + 30,
            plain: plain);

    test('写真の上の文字は、名前として出さない', () {
      final result = matcher.match([
        [
          [
            word('WINNERS', 0, 0, plain: 0.1),
            word('HEBER', 300, 0, plain: 0.2)
          ],
          [word('大森', 0, 100), word('西川', 200, 100)],
        ]
      ], [
        member('晴直')
      ]);
      expect(result.unmatchedNames, ['大森', '西川']);
    });

    test('最後の行に1人だけの名前も出す', () {
      final result = matcher.match([
        [
          [word('大森', 0, 0), word('西川', 200, 0)],
          [word('東山', 0, 100)],
        ]
      ], [
        member('晴直')
      ]);
      expect(result.unmatchedNames, ['大森', '西川', '東山']);
    });

    test('文字の高さほど空いていれば、長い名前どうしでも分ける', () {
      // 「とも（相」と「やまぐちた」は、高さ30に対して34しか空いていない。
      final result = matcher.match([
        [
          [
            word('とも', 0, 0),
            word('（', 64, 0),
            word('相', 90, 0),
            word('やまぐちた', 154, 0),
          ],
        ]
      ], [
        member('晴直')
      ]);
      expect(result.unmatchedNames, ['とも（相', 'やまぐちた']);
    });

    test('1人が名前の頭で2つの名前に当たるときは、決めずに選んでもらう', () {
      final result = matcher.match([
        [
          [
            word('篠田', 0, 0),
            word('健太', 64, 0),
            word('篠田', 300, 0),
            word('美咲', 364, 0)
          ],
        ]
      ], [
        member('篠田')
      ]);
      expect(result.matches, isEmpty);
      expect(result.unmatchedNames, ['篠田健太', '篠田美咲']);
    });
  });

  test('「登録しない」を前に選んだ文字は、当たらなかった名前に出さない', () {
    final result = matcher.match(fixture(), [member('晴直')],
        ignoredNames: ['bhre', AttendanceImageMatcher.normalize('SHARE')]);
    expect(result.unmatchedNames, hasLength(16));
    expect(result.unmatchedNames, isNot(contains('BHRE')));
    expect(result.unmatchedNames, isNot(contains('SHARE')));
  });

  test('比べるときは、空白・かっこ・全角半角・カタカナとひらがなの違いを無視する', () {
    expect(AttendanceImageMatcher.normalize('とも（相田）'), 'とも相田');
    expect(AttendanceImageMatcher.normalize('Ｔｏｍｏｙａ U'), 'tomoyau');
    expect(AttendanceImageMatcher.normalize('ヒロキチ'), 'ひろきち');
  });
}
