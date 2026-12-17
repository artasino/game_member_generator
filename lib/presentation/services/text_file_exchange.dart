import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

/// 文字のファイルを書き出す・読み込む。
///
/// 共有の画面を出し、「ファイルに保存」などで保存してもらう
/// （共有できないブラウザではダウンロードになる）。
class TextFileExchange {
  const TextFileExchange();

  /// 書き出す。共有の画面で取り消されたときは false を返す。
  Future<bool> save({
    required String content,
    required String fileName,
    required String mimeType,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: fileName, mimeType: mimeType)],
      ),
    );
    return result.status != ShareResultStatus.dismissed;
  }

  /// 読み込む。ファイルが選ばれなかったときは null を返す。
  Future<({String content, String? extension, String name, int size})?> pick(
    List<String> extensions,
  ) async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.first;
    final String content;
    if (file.bytes != null) {
      content = utf8.decode(file.bytes!);
    } else {
      return null;
    }
    return (
      content: content,
      extension: file.extension?.toLowerCase(),
      name: file.name,
      size: file.size,
    );
  }
}
