import 'dart:convert';
import 'dart:typed_data';

import '../../domain/services/attendance_image_matcher.dart';
import 'text_recognition/stub.dart'
    if (dart.library.js_interop) 'text_recognition/web.dart' as platform;

/// 画像の文字を端末の中で読む（Web 版のみ。Tesseract.js を使う）。
/// 初めて使うときに、文字認識の部品と日本語のデータ（合わせて約6MB）を
/// 読み込む。2回目からはブラウザに保存したものを使う。画像は外に送らない。
class TextRecognition {
  const TextRecognition();

  bool get isAvailable => platform.isAvailable;

  /// 読み方ごとに、行ごとの語の並びを返す。
  Future<List<List<List<OcrWord>>>> recognize(Uint8List imageBytes) async {
    final json = await platform.recognize(imageBytes);
    return [
      for (final pass in jsonDecode(json) as List)
        [
          for (final line in pass as List)
            [
              for (final word in line as List)
                OcrWord.fromJson(Map<String, dynamic>.from(word as Map)),
            ],
        ],
    ];
  }
}
