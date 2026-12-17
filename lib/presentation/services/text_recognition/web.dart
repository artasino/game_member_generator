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
  function luminance(pixels, i) {
    return 0.299 * pixels[i] + 0.587 * pixels[i + 1] + 0.114 * pixels[i + 2];
  }

  // 画像でいちばん多い明るさ（16段階）を背景の明るさとする。
  function backgroundOf(pixels) {
    const counts = new Array(16).fill(0);
    for (let i = 0; i < pixels.length; i += 4 * 7) {
      counts[Math.min(15, Math.floor(luminance(pixels, i) / 16))]++;
    }
    return counts.indexOf(Math.max(...counts)) * 16 + 8;
  }

  // 語の枠のうち、背景と同じ明るさのところの割合。名前は無地の背景の上に
  // あるので高く、写真の上の文字は低い。
  function plainRatio(image, background, box) {
    const [x0, y0, x1, y1] = box;
    let plain = 0;
    let all = 0;
    for (let y = Math.max(0, y0); y < Math.min(image.height, y1); y += 2) {
      for (let x = Math.max(0, x0); x < Math.min(image.width, x1); x += 2) {
        all++;
        const l = luminance(image.data, (y * image.width + x) * 4);
        if (Math.abs(l - background) < 24) plain++;
      }
    }
    return all ? Math.round((plain / all) * 100) / 100 : 0;
  }

  function toLines(data, image, background) {
    const lines = [];
    for (const block of data.blocks || []) {
      for (const paragraph of block.paragraphs) {
        for (const line of paragraph.lines) {
          lines.push(line.words.map((w) => {
            const box = [w.bbox.x0, w.bbox.y0, w.bbox.x1, w.bbox.y1];
            return {
              t: w.text,
              c: Math.round(w.confidence),
              b: box,
              p: plainRatio(image, background, box),
            };
          }));
        }
      }
    }
    return lines;
  }

  async function imageOf(blob) {
    const bitmap = await createImageBitmap(blob);
    const canvas = document.createElement('canvas');
    canvas.width = bitmap.width;
    canvas.height = bitmap.height;
    const context = canvas.getContext('2d');
    context.drawImage(bitmap, 0, 0);
    return context.getImageData(0, 0, canvas.width, canvas.height);
  }

  // 濃い文字だけを黒、ほかを白にする。写真の部分を文字と読み違えにくくなる。
  async function darkTextOnly(original) {
    const image = new ImageData(
        new Uint8ClampedArray(original.data), original.width, original.height);
    const canvas = document.createElement('canvas');
    canvas.width = image.width;
    canvas.height = image.height;
    const context = canvas.getContext('2d');
    const pixels = image.data;
    for (let i = 0; i < pixels.length; i += 4) {
      const value = luminance(pixels, i) < 140 ? 0 : 255;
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
      // 英語のデータも足すと、日本語の名前を英字と読み違えやすくなる。
      // 日本語のデータだけでも英字の名前は読める。
      window.gmgTesseractWorker = Tesseract.createWorker(['jpn'], 1);
    }
    const worker = await window.gmgTesseractWorker;
    const blob = new Blob([bytes]);
    const image = await imageOf(blob);
    const background = backgroundOf(image.data);
    await worker.setParameters({ tessedit_pageseg_mode: '6' });
    const first = await worker.recognize(blob, {}, { blocks: true });
    await worker.setParameters({ tessedit_pageseg_mode: '11' });
    const second =
        await worker.recognize(await darkTextOnly(image), {}, { blocks: true });
    return JSON.stringify([
      toLines(first.data, image, background),
      toLines(second.data, image, background),
    ]);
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
