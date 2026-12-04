import 'dart:js_interop';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';
import 'package:web/web.dart' as web;

import '../constants.dart';

/// Web ブラウザ向け 画像ダウンロード＆Web Share API 処理
class ImageSaver {
  const ImageSaver._();

  static Future<String> savePng(Uint8List pngBytes) async {
    final String fileName =
        'www_shot_${DateTime.now().millisecondsSinceEpoch}.png';
    final web.Blob blob = web.Blob(
      <JSAny>[pngBytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/png'),
    );
    final String url = web.URL.createObjectURL(blob);

    try {
      final web.HTMLAnchorElement anchor =
          web.document.createElement('a') as web.HTMLAnchorElement
            ..href = url
            ..download = fileName
            ..style.display = 'none';
      web.document.body?.appendChild(anchor);
      anchor.click();
      anchor.remove();
      return '画像をダウンロードしました！';
    } finally {
      web.URL.revokeObjectURL(url);
    }
  }

  static Future<void> sharePng(Uint8List pngBytes) async {
    final String fileName =
        'www_shot_${DateTime.now().millisecondsSinceEpoch}.png';
    final XFile xfile = XFile.fromData(
      pngBytes,
      mimeType: 'image/png',
      name: fileName,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[xfile],
        text: kShareHashtag,
      ),
    );
  }
}
