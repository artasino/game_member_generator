import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

/// 文字のファイルを書き出す・読み込む。
///
/// PCでは保存先を選ぶ画面を出す。スマートフォンとWeb版では共有の画面を出し、
/// 「ファイルに保存」などで保存してもらう（共有できないブラウザではダウンロードになる）。
class TextFileExchange {
  const TextFileExchange();

  /// 書き出す。保存先を選ぶ画面や共有の画面で取り消されたときは false を返す。
  Future<bool> save({
    required String content,
    required String fileName,
    required String extension,
    required String mimeType,
  }) async {
    if (!kIsWeb &&
        (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      final outputFile = await FilePicker.saveFile(
        dialogTitle: '保存先を選択してください',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: [extension],
      );
      if (outputFile == null) return false;
      final path = outputFile.toLowerCase().endsWith('.$extension')
          ? outputFile
          : '$outputFile.$extension';
      await File(path).writeAsString(content);
      return true;
    }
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
      withData: kIsWeb,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.first;
    final String content;
    if (file.bytes != null) {
      content = utf8.decode(file.bytes!);
    } else if (!kIsWeb && file.path != null) {
      content = await File(file.path!).readAsString();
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
