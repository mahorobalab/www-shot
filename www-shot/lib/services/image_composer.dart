import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/stamp_state.dart';
import '../widgets/stamp_overlay.dart';

/// 撮影した静止画にスタンプを焼き込んでPNGバイト列を生成するサービス（Android / Web 共通）
class ImageComposer {
  const ImageComposer._();

  static const double _maxOutputLongSide = 1920.0;

  /// [rawBytes] の写真データと [stamp] を [viewportSize] と同じ画角・比率で合成し、
  /// PNGバイト列を返す。
  static Future<Uint8List> compose({
    required Uint8List rawBytes,
    required StampState stamp,
    required Size viewportSize,
    bool mirrorHorizontal = false,
  }) async {
    final ui.Codec codec = await ui.instantiateImageCodec(rawBytes);
    final ui.FrameInfo frameInfo = await codec.getNextFrame();
    final ui.Image srcImage = frameInfo.image;

    try {
      final Size srcSize = Size(
        srcImage.width.toDouble(),
        srcImage.height.toDouble(),
      );

      final Size outputSize = _computeOutputSize(
        viewportSize: viewportSize,
        srcSize: srcSize,
      );

      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, outputSize.width, outputSize.height),
      );

      // 背景写真をプレビューと同じ BoxFit.cover でクロップ描画
      final FittedSizes fitted = applyBoxFit(
        BoxFit.cover,
        srcSize,
        outputSize,
      );
      final Rect srcRect = Alignment.center.inscribe(
        fitted.source,
        Offset.zero & srcSize,
      );
      final Rect dstRect = Alignment.center.inscribe(
        fitted.destination,
        Offset.zero & outputSize,
      );

      canvas.save();
      if (mirrorHorizontal) {
        canvas.translate(outputSize.width, 0);
        canvas.scale(-1, 1);
      }
      canvas.drawImageRect(
        srcImage,
        srcRect,
        dstRect,
        Paint()..filterQuality = FilterQuality.high,
      );
      canvas.restore();

      // スタンプ文字を描画（プレビューと同一の相対座標・サイズ比率）
      _drawStamp(canvas: canvas, outputSize: outputSize, stamp: stamp);

      final ui.Picture picture = recorder.endRecording();
      final ui.Image composedImage = await picture.toImage(
        outputSize.width.round(),
        outputSize.height.round(),
      );

      try {
        final ByteData? pngBytes = await composedImage.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (pngBytes == null) {
          throw StateError('画像のPNG変換に失敗しました。');
        }
        return pngBytes.buffer.asUint8List();
      } finally {
        composedImage.dispose();
      }
    } finally {
      srcImage.dispose();
    }
  }

  static Size _computeOutputSize({
    required Size viewportSize,
    required Size srcSize,
  }) {
    final double aspect = viewportSize.width / viewportSize.height;
    final double srcLongSide = srcSize.width > srcSize.height
        ? srcSize.width
        : srcSize.height;
    final double targetLongSide = srcLongSide.clamp(720.0, _maxOutputLongSide);

    if (aspect >= 1.0) {
      return Size(targetLongSide, targetLongSide / aspect);
    } else {
      return Size(targetLongSide * aspect, targetLongSide);
    }
  }

  static void _drawStamp({
    required Canvas canvas,
    required Size outputSize,
    required StampState stamp,
  }) {
    final double fontSize = outputSize.width * StampOverlay.baseFontSizeRatio;
    final double strokeWidth = fontSize * StampOverlay.strokeWidthRatio;

    final TextPainter strokePainter = TextPainter(
      text: TextSpan(
        text: stamp.text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          height: 1.1,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round
            ..color = stamp.strokeColor,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();

    final TextPainter fillPainter = TextPainter(
      text: TextSpan(
        text: stamp.text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          height: 1.1,
          color: stamp.fillColor,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();

    final Offset center = Offset(
      stamp.normalizedOffset.dx * outputSize.width,
      stamp.normalizedOffset.dy * outputSize.height,
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(stamp.rotation);
    canvas.scale(stamp.scale);

    final Offset textOrigin = Offset(
      -fillPainter.width / 2,
      -fillPainter.height / 2,
    );
    strokePainter.paint(canvas, textOrigin);
    fillPainter.paint(canvas, textOrigin);
    canvas.restore();
  }
}
