import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../constants.dart';

/// モバイル・デスクトップ（IO）向け 画像保存＆シェア処理
class ImageSaver {
  const ImageSaver._();

  static Future<String> savePng(Uint8List pngBytes) async {
    final bool hasAccess = await Gal.hasAccess(toAlbum: false);
    if (!hasAccess) {
      final bool granted = await Gal.requestAccess(toAlbum: false);
      if (!granted) {
        throw StateError('写真への保存権限が許可されませんでした');
      }
    }

    final File tempFile = await _writeTempFile(pngBytes);
    try {
      await Gal.putImage(tempFile.path);
      return 'ギャラリーに保存しました！';
    } finally {
      if (await tempFile.exists()) {
        await tempFile.delete().catchError((_) => tempFile);
      }
    }
  }

  static Future<void> sharePng(Uint8List pngBytes) async {
    final File tempFile = await _writeTempFile(pngBytes);
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(tempFile.path, mimeType: 'image/png')],
        text: kShareHashtag,
      ),
    );
  }

  static Future<File> _writeTempFile(Uint8List pngBytes) async {
    final Directory tempDir = await getTemporaryDirectory();
    final String fileName =
        'www_shot_${DateTime.now().millisecondsSinceEpoch}.png';
    final File file = File('${tempDir.path}/$fileName');
    await file.writeAsBytes(pngBytes, flush: true);
    return file;
  }
}
