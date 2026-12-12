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
List<List<List<OcrWord>>> fixture() {
  final json = jsonDecode(
      File('test/fixtures/attendance_ocr_passes.json').readAsStringSync());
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

  test('比べるときは、空白・かっこ・全角半角・カタカナとひらがなの違いを無視する', () {
    expect(AttendanceImageMatcher.normalize('とも（相原）'), 'とも相原');
    expect(AttendanceImageMatcher.normalize('Ｔｏｍｏｙａ U'), 'tomoyau');
    expect(AttendanceImageMatcher.normalize('ヒロキチ'), 'ひろきち');
  });
}
