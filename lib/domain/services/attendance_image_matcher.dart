import 'dart:math';

import '../entities/player.dart';

/// 文字認識で読んだ1語。座標は画像のピクセル。
class OcrWord {
  final String text;

  /// 0〜100。
  final double confidence;
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// 枠のうち、画像の背景と同じ明るさのところの割合（0〜1）。名前は無地の
  /// 背景の上にあるので高く、写真の上の文字は低い。わからなければ null。
  final double? plain;

  const OcrWord(
    this.text, {
    required this.confidence,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.plain,
  });

  double get height => bottom - top;

  /// `{"t": 文字, "c": 確からしさ, "b": [左, 上, 右, 下], "p": 背景の割合}` の
  /// 形から読む。
  factory OcrWord.fromJson(Map<String, dynamic> json) {
    final box = (json['b'] as List).map((v) => (v as num).toDouble()).toList();
    return OcrWord(
      '${json['t']}',
      confidence: (json['c'] as num).toDouble(),
      left: box[0],
      top: box[1],
      right: box[2],
      bottom: box[3],
      plain: (json['p'] as num?)?.toDouble(),
    );
  }
}

/// 参加表で見つかったメンバー。
class AttendanceMatch {
  final Player player;

  /// 登録名・よみがな・別名のうち、どれで見つかったか。
  final String matchedName;

  const AttendanceMatch(this.player, this.matchedName);
}

class AttendanceMatchResult {
  final List<AttendanceMatch> matches;

  /// 名前らしいのに、どのメンバーにも当たらなかった文字。
  final List<String> unmatchedNames;

  /// 画像にある「参加 18」の人数。読めなければ null。
  final int? listedCount;

  const AttendanceMatchResult(
      this.matches, this.unmatchedNames, this.listedCount);
}

/// 参加表（LINE の出欠一覧など）のスクリーンショットを文字認識した結果から、
/// 参加しているメンバーを探す。
///
/// 読んだ文字から名前を取り出すのではなく、登録メンバーの名前（表示名・
/// よみがな・別名）が読んだ文字の中にあるかを探す。写真の部分を文字と
/// 読み違えたゴミが混ざっても影響しにくく、1〜2文字の読み違いも許せる。
class AttendanceImageMatcher {
  const AttendanceImageMatcher();

  /// 3文字以上の名前は、この割合以上の文字が同じ順に並んでいれば一致とする。
  static const minimumSimilarity = 0.75;

  /// 語の枠のうち背景と同じところがこの割合より少なければ、写真の上の文字とする。
  static const minimumPlain = 0.35;

  /// [passes] は同じ画像を読み方を変えて読んだ結果。読み違いは読み方ごとに
  /// 違うので、どれかで見つかれば見つかったとする。当たらなかった名前は、
  /// 最初の読み方の結果から出す。[ignoredNames] は、「登録しない」を前に
  /// 選んだ文字（[normalize] したもの）で、当たらなかった名前に出さない。
  AttendanceMatchResult match(
      List<List<List<OcrWord>>> passes, List<Player> players,
      {Iterable<String> ignoredNames = const []}) {
    final cellsByPass = <List<_Cell>>[];
    for (final lines in passes) {
      cellsByPass.add(_cells(lines));
    }
    final sources = [for (final cells in cellsByPass) ..._sources(cells)];
    // 見つかった名前が画像のどこにあるか。読み方が違っても同じ場所の文字は
    // 1人にしか使わない。
    final used = <_Box>[];
    final candidates = <_Candidate>[];
    for (final player in players) {
      for (final name in _namesOf(player)) {
        final key = normalize(name);
        if (key.isEmpty) continue;
        for (final source in sources) {
          final found = _bestWindow(key, source);
          if (found != null) {
            candidates.add(_Candidate(player, name, key, source, found));
          }
        }
      }
    }
    // 名前の頭か終わりだけで見つけた人が、同じ名前に2人以上いれば
    // （「篠原 健太」に「篠原」と「健太」）、また1人が2つの名前に当たれば
    // （「篠原」が「篠原 健太」と「篠原 菜南」に）、決められないので見つけない。
    final partial = candidates.where((c) => c.window.isPartial).toList();
    candidates.removeWhere((candidate) {
      if (!candidate.window.isPartial) return false;
      bool sameName(_Candidate other) => other.source.boxes
          .any((box) => candidate.source.boxes.any(box.overlaps));
      return partial.any((other) => other.player.id != candidate.player.id
          ? sameName(other)
          : !sameName(other));
    });
    // よく一致するもの、長い名前のものから決める。読んだ文字は1人にしか
    // 使わないので、「たなかゆな」の中の「ゆな」で別人を見つけることはない。
    candidates.sort((a, b) {
      final score = b.window.score.compareTo(a.window.score);
      if (score != 0) return score;
      return b.key.length.compareTo(a.key.length);
    });
    final matches = <AttendanceMatch>[];
    final matchedIds = <String>{};
    for (final candidate in candidates) {
      if (matchedIds.contains(candidate.player.id)) continue;
      final boxes = candidate.source.boxes
          .sublist(candidate.window.start, candidate.window.end);
      if (boxes.any((box) => used.any(box.overlaps))) continue;
      // 名前の頭か終わりだけで見つけたときは、名前1つ分をまるごとその人に使う。
      used.addAll(candidate.window.isPartial ? candidate.source.boxes : boxes);
      matchedIds.add(candidate.player.id);
      matches.add(AttendanceMatch(
        candidate.player,
        candidate.name,
      ));
    }
    return AttendanceMatchResult(
      matches,
      [
        for (final name in _unmatchedNames(cellsByPass, used))
          if (!ignoredNames.contains(normalize(name))) name,
      ],
      passes.map(_listedCount).nonNulls.firstOrNull,
    );
  }

  /// 比べるために、空白・かっこ・記号を除き、全角英数字を半角に、
  /// カタカナをひらがなに、英字を小文字にそろえる。
  static String normalize(String text) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      var code = rune;
      if (code >= 0xFF01 && code <= 0xFF5E) code -= 0xFEE0;
      if (code >= 0x30A1 && code <= 0x30F6) code -= 0x60;
      final char = String.fromCharCode(code).toLowerCase();
      if (_ignored.hasMatch(char)) continue;
      buffer.write(char);
    }
    return buffer.toString();
  }

  static final _ignored =
      RegExp(r'[\s_()\[\]{}「」『』【】（）|｜・.,、。…:;!?"' "'" r'`~^*+=<>/\\@#$%&-]');

  static Iterable<String> _namesOf(Player player) sync* {
    for (final name in {player.name, player.yomigana, ...player.aliases}) {
      yield name;
      // 「とも（相原）」は「とも」「相原」でも探す。
      final bracket = RegExp(r'^(.+?)[（(](.+?)[）)]?$').firstMatch(name.trim());
      if (bracket != null) {
        yield bracket.group(1)!;
        yield bracket.group(2)!;
      }
    }
  }

  /// 行の中の語を、大きく間が空くところで区切って、名前1つ分ずつにする。
  static List<_Cell> _cells(List<List<OcrWord>> lines) {
    final cells = <_Cell>[];
    for (final line in lines) {
      // 名前の間は文字の高さより空いている。高さは行の中央値を使う
      // （読み違えた字は枠が大きくなることがあるため）。長い名前どうしは
      // 文字の高さほどしか空かないことがある。
      final heights = [for (final w in line) w.height]..sort();
      final spacing = heights.isEmpty ? 0 : heights[heights.length ~/ 2];
      _Cell? current;
      for (final word in line) {
        // 写真の上の文字は名前ではない。
        if ((word.plain ?? 1) < minimumPlain) continue;
        final text = normalize(word.text);
        final gap =
            current == null ? double.infinity : word.left - current.right;
        if (text.isEmpty) {
          // 「とも（相原）」のかっこは、名前の一部として間を詰める。
          if (current != null &&
              RegExp(r'^[()（）]+$').hasMatch(word.text.trim()) &&
              gap < spacing * 1.3) {
            current.add(word, '');
          }
          continue;
        }
        // 英字と日本語の境目でも区切る（「Tomoya U」「たなかゆな」が
        // 近くに並んでいても、別の名前として扱う）。
        final sameScript = current != null &&
            _isLatin(current.text[current.text.length - 1]) ==
                _isLatin(text[0]);
        // 「Tomoya U」の頭文字のような英字1文字は、少し離れていてもつなげる。
        final initial = text.length == 1 && _isLatin(text);
        if (current != null &&
            sameScript &&
            gap < (initial ? spacing * 2 : spacing)) {
          current.add(word, text);
        } else {
          current = _Cell(cells.length, word, text);
          cells.add(current);
        }
      }
    }
    return cells;
  }

  static bool _isLatin(String char) => RegExp(r'[a-z0-9]').hasMatch(char);

  /// 探す対象。名前1つ分ずつに加え、すぐ下に折り返した続きがあれば
  /// つなげたものも入れる（「なかむら か / な」→「なかむらかな」）。
  static List<_Source> _sources(List<_Cell> cells) {
    final sources = [
      for (final cell in cells) _Source.of([cell])
    ];
    for (final upper in cells) {
      for (final lower in cells) {
        if (_isWrapped(upper, lower)) sources.add(_Source.of([upper, lower]));
      }
    }
    return sources;
  }

  static _Window? _bestWindow(String key, _Source source) {
    final text = source.text;
    if (key.length <= 2) {
      // 1〜2文字の名前は、名前1つ分がその名前だけのときに限る。
      if (text == key) return _Window(0, text.length, 1);
      // 「とも（相原）」の「とも」のように、かっこの前だけがその名前のとき。
      if (text.startsWith(key) && source.brackets.contains(key.length)) {
        return _Window(0, key.length, 1);
      }
      // ただし漢字2文字の名前は、名前1つ分の頭か終わりにあれば見つける
      // （「健太」「上山」を「篠原 健太」「上上山」から）。ひらがなの名前は
      // 「ゆき」と「みゆき」のように別の人の名前に入っていることが多いので除く。
      if (key.length == 2 &&
          _kanji.hasMatch(key) &&
          text.length <= key.length + 4) {
        if (text.startsWith(key)) return _Window(0, 2, 0.9, isPartial: true);
        if (text.endsWith(key)) {
          return _Window(text.length - 2, text.length, 0.9, isPartial: true);
        }
      }
      return null;
    }
    _Window? best;
    for (var length = key.length - 1; length <= key.length + 1; length++) {
      if (length > text.length) break;
      for (var start = 0; start + length <= text.length; start++) {
        final window = text.substring(start, start + length);
        final score = _lcs(key, window) / max(key.length, length);
        if (score < minimumSimilarity) continue;
        if (best == null || score > best.score) {
          best = _Window(start, start + length, score);
        }
      }
    }
    return best;
  }

  static final _kanji = RegExp(r'^[\u4E00-\u9FFF々]+$');

  static int _lcs(String a, String b) {
    final row = List.filled(b.length + 1, 0);
    for (var i = 0; i < a.length; i++) {
      var previous = 0;
      for (var j = 1; j <= b.length; j++) {
        final saved = row[j];
        row[j] = a[i] == b[j - 1] ? previous + 1 : max(row[j], row[j - 1]);
        previous = saved;
      }
    }
    return row[b.length];
  }

  /// どのメンバーにも当たらなかった名前らしい文字。最初の読み方から順に
  /// 集め、すでに出した名前と同じ場所にあるものは除く。
  static List<String> _unmatchedNames(
      List<List<_Cell>> cellsByPass, List<_Box> used) {
    final candidates = <(String, List<_Box>, double)>[];
    for (final (pass, cells) in cellsByPass.indexed) {
      for (final candidate in _unmatchedInPass(cells, used)) {
        // 2つ目からの読み方は、最初の読み方で読めなかった名前を補うためのもの。
        // ゴミを出さないよう、確からしさの高いものだけにする。
        if (pass > 0 && candidate.$3 < 75) continue;
        candidates.add(candidate);
      }
    }
    // 同じ場所を読み方ごとに違う文字で読んでいれば、最初の読み方を出す
    // （名前1つ分のまとまりは、最初の読み方の方が崩れにくい）。
    final names = <(String, _Box)>[];
    final listed = <_Box>[];
    for (final (text, boxes, _) in candidates) {
      if (boxes.any((box) => listed.any(box.overlaps))) continue;
      names.add((text, boxes.first));
      listed.addAll(boxes);
    }
    // 画像の上から、同じ行の中は左から並べる。
    names.sort((a, b) {
      final (_, boxA) = a;
      final (_, boxB) = b;
      final height = min(boxA.bottom - boxA.top, boxB.bottom - boxB.top);
      if ((boxA.top - boxB.top).abs() > height / 2) {
        return boxA.top.compareTo(boxB.top);
      }
      return boxA.left.compareTo(boxB.left);
    });
    return [for (final (text, _) in names) text];
  }

  static List<(String, List<_Box>, double)> _unmatchedInPass(
      List<_Cell> cells, List<_Box> used) {
    final matchedCells = {
      for (final cell in cells)
        if (cell.boxes.any((box) => used.any(box.overlaps))) cell.id,
    };
    // 見つかった名前のすぐ下に折り返した続き（「とも（相」の下の「原）」）も、
    // その人の名前の一部として出さない。
    matchedCells.addAll([
      for (final lower in cells)
        if (cells.any((upper) =>
            matchedCells.contains(upper.id) && _isWrapped(upper, lower)))
          lower.id,
    ]);
    bool nameLike(_Cell cell) =>
        !_listedPattern.hasMatch(cell.text) &&
        RegExp(r'[^\dー]').hasMatch(cell.text);
    // 名前の行を探す。写真の部分を読み違えたゴミは確からしさが低いので、
    // 見つかった名前がある行か、名前らしい文字が2つ以上並び、その確からしさの
    // 平均が高い行だけを名前の行とする。
    final rows = <List<_Cell>>[];
    for (final cell in [...cells.where(nameLike)]
      ..sort((a, b) => a.center.compareTo(b.center))) {
      final row = rows.lastOrNull;
      if (row != null &&
          cell.center > row.first.top &&
          cell.center < row.first.bottom) {
        row.add(cell);
      } else {
        rows.add([cell]);
      }
    }
    // 背景がわかるときは写真の上の文字をもう除いてあるので、1人だけの行
    // （最後の行など）でも、確からしさが高ければ名前とする。
    final onNameRow = <int>{
      for (final row in rows)
        if (row.any((c) => matchedCells.contains(c.id)) ||
            row.length >= 2 &&
                row.map((c) => c.confidence).reduce((a, b) => a + b) /
                        row.length >=
                    60)
          for (final cell in row) cell.id,
      for (final cell in cells)
        if (cell.hasPlain && cell.confidence >= 60) cell.id,
    };

    final names = <(String, List<_Box>, double)>[];
    final taken = <int>{};
    for (final cell in cells) {
      if (taken.contains(cell.id) || matchedCells.contains(cell.id)) continue;
      if (!onNameRow.contains(cell.id)) continue;
      var text = cell.raw;
      final boxes = [...cell.boxes];
      // 折り返した続きもつなげる。
      for (final lower in cells) {
        if (taken.contains(lower.id) ||
            matchedCells.contains(lower.id) ||
            lower.top <= cell.top ||
            lower.top - cell.bottom > cell.height * 0.8) {
          continue;
        }
        final center = (lower.left + lower.right) / 2;
        if (center < cell.left || center > cell.right) continue;
        text += lower.raw;
        boxes.addAll(lower.boxes);
        taken.add(lower.id);
        break;
      }
      taken.add(cell.id);
      names.add((text, boxes, cell.confidence));
    }
    return names;
  }

  /// [lower] が [upper] の名前の続きとして、すぐ下に折り返したものか。
  static bool _isWrapped(_Cell upper, _Cell lower) {
    if (lower.top <= upper.top ||
        lower.top - upper.bottom > upper.height * 0.8 ||
        lower.top < upper.bottom - upper.height * 0.5) {
      return false;
    }
    final center = (lower.left + lower.right) / 2;
    return center >= upper.left && center <= upper.right;
  }

  static final _listedPattern = RegExp(r'^参加\d*$');

  static int? _listedCount(List<List<OcrWord>> lines) {
    for (final line in lines) {
      final text = line.map((w) => w.text).join();
      final found = RegExp(r'参加\s*(\d+)').firstMatch(text);
      if (found != null) return int.parse(found.group(1)!);
    }
    return null;
  }
}

class _Cell {
  final int id;
  final StringBuffer _text = StringBuffer();
  final StringBuffer _raw = StringBuffer();
  double left;
  double top;
  double right;
  double bottom;
  double _confidenceSum = 0;
  int _count = 0;

  /// text の各文字の、画像の中の枠（語の枠を文字数で等分したもの）。
  final List<_Box> boxes = [];

  /// text の中で、かっこが始まる位置。
  final Set<int> brackets = {};

  _Cell(this.id, OcrWord word, String text)
      : left = word.left,
        top = word.top,
        right = word.right,
        bottom = word.bottom {
    add(word, text, first: true);
  }

  void add(OcrWord word, String text, {bool first = false}) {
    if (!first) {
      // 元の文字では、日本語の文字の間に入る空白は省き、英字の間だけ残す。
      final ascii = RegExp(r'^[A-Za-z0-9]');
      if (ascii.hasMatch(word.text) && ascii.hasMatch(raw[raw.length - 1])) {
        _raw.write(' ');
      }
    }
    // 「とも（相原）」のかっこの位置を、text の中の位置で覚えておく。
    if (RegExp(r'^[(（]').hasMatch(word.text.trim())) {
      brackets.add(_text.length);
    } else if (RegExp(r'[(（]').hasMatch(word.text)) {
      final before = word.text.split(RegExp(r'[(（]')).first;
      brackets
          .add(_text.length + AttendanceImageMatcher.normalize(before).length);
    }
    _text.write(text);
    _raw.write(word.text);
    final width = (word.right - word.left) / max(text.length, 1);
    for (var i = 0; i < text.length; i++) {
      boxes.add(_Box(word.left + width * i, word.top,
          word.left + width * (i + 1), word.bottom));
    }
    left = min(left, word.left);
    top = min(top, word.top);
    right = max(right, word.right);
    bottom = max(bottom, word.bottom);
    if (word.plain != null) hasPlain = true;
    _confidenceSum += word.confidence;
    _count++;
  }

  String get text => _text.toString();
  String get raw => _raw.toString().replaceAll(RegExp(r'[_|｜]'), '');
  double get height => bottom - top;
  double get center => (top + bottom) / 2;
  double get confidence => _confidenceSum / _count;

  /// 背景の割合がわかる語でできているか。
  bool hasPlain = false;
}

class _Source {
  final String text;
  final List<_Box> boxes;

  /// かっこが始まる位置（最初の名前1つ分の中のもの）。
  final Set<int> brackets;

  const _Source(this.text, this.boxes, this.brackets);

  factory _Source.of(List<_Cell> cells) => _Source(
        cells.map((cell) => cell.text).join(),
        [for (final cell in cells) ...cell.boxes],
        cells.first.brackets,
      );
}

/// 文字1つ分の枠。
class _Box {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const _Box(this.left, this.top, this.right, this.bottom);

  /// 小さい方の枠の半分以上が重なるか。
  bool overlaps(_Box other) {
    final width = min(right, other.right) - max(left, other.left);
    final height = min(bottom, other.bottom) - max(top, other.top);
    if (width <= 0 || height <= 0) return false;
    final smaller = min((right - left) * (bottom - top),
        (other.right - other.left) * (other.bottom - other.top));
    return width * height >= smaller * 0.5;
  }
}

class _Window {
  final int start;
  final int end;
  final double score;

  /// 名前1つ分の頭か終わりだけで見つけたか。
  final bool isPartial;

  const _Window(this.start, this.end, this.score, {this.isPartial = false});
}

class _Candidate {
  final Player player;
  final String name;
  final String key;
  final _Source source;
  final _Window window;

  const _Candidate(this.player, this.name, this.key, this.source, this.window);
}
