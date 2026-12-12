import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const isAvailable = true;

const _tesseractUrl =
    'https://cdn.jsdelivr.net/npm/tesseract.js@7.0.0/dist/tesseract.min.js';

/// Tesseract.js で読み、読み方ごとに、行ごとの語（文字・確からしさ・枠）の
/// JSON にする。使う人が多くないので、使うときに初めて読み込む。
const _helper = r'''
(function () {
  function toLines(data) {
    const lines = [];
    for (const block of data.blocks || []) {
      for (const paragraph of block.paragraphs) {
        for (const line of paragraph.lines) {
          lines.push(line.words.map((w) => ({
            t: w.text,
            c: Math.round(w.confidence),
            b: [w.bbox.x0, w.bbox.y0, w.bbox.x1, w.bbox.y1],
          })));
        }
      }
    }
    return lines;
  }

  // 濃い文字だけを黒、ほかを白にする。写真の部分を文字と読み違えにくくなる。
  async function darkTextOnly(blob) {
    const bitmap = await createImageBitmap(blob);
    const canvas = document.createElement('canvas');
    canvas.width = bitmap.width;
    canvas.height = bitmap.height;
    const context = canvas.getContext('2d');
    context.drawImage(bitmap, 0, 0);
    const image = context.getImageData(0, 0, canvas.width, canvas.height);
    const pixels = image.data;
    for (let i = 0; i < pixels.length; i += 4) {
      const luminance =
          0.299 * pixels[i] + 0.587 * pixels[i + 1] + 0.114 * pixels[i + 2];
      const value = luminance < 140 ? 0 : 255;
      pixels[i] = pixels[i + 1] = pixels[i + 2] = value;
    }
    context.putImageData(image, 0, 0);
    return await new Promise((resolve) => canvas.toBlob(resolve, 'image/png'));
  }

  // 読み違いは読み方ごとに違うので、元の画像を1つの文字の塊として読む（PSM 6）読み方と、
  // 濃い文字だけにした画像を文字がまばらな前提（PSM 11）で読む読み方の
  // 2通りで読む。
  window.gmgRecognizeText = async function (bytes) {
    if (!window.gmgTesseractWorker) {
      window.gmgTesseractWorker = Tesseract.createWorker(['jpn', 'eng'], 1);
    }
    const worker = await window.gmgTesseractWorker;
    const blob = new Blob([bytes]);
    await worker.setParameters({ tessedit_pageseg_mode: '6' });
    const first = await worker.recognize(blob, {}, { blocks: true });
    await worker.setParameters({ tessedit_pageseg_mode: '11' });
    const second =
        await worker.recognize(await darkTextOnly(blob), {}, { blocks: true });
    return JSON.stringify([toLines(first.data), toLines(second.data)]);
  };
})();
''';

Future<void>? _loading;

Future<void> _load() => _loading ??= () async {
      final script = web.HTMLScriptElement()..src = _tesseractUrl;
      final loaded = Completer<void>();
      script.onload = ((web.Event _) => loaded.complete()).toJS;
      script.onerror = ((web.Event _) =>
          loaded.completeError(StateError('文字認識の部品を読み込めませんでした'))).toJS;
      web.document.head!.append(script);
      try {
        await loaded.future;
      } catch (_) {
        script.remove();
        _loading = null;
        rethrow;
      }
      web.document.head!.append(web.HTMLScriptElement()..text = _helper);
    }();

Future<String> recognize(Uint8List imageBytes) async {
  await _load();
  final result = globalContext.callMethod<JSPromise<JSString>>(
      'gmgRecognizeText'.toJS, imageBytes.toJS);
  return (await result.toDart).toDart;
}
