import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../constants.dart';
import '../models/stamp_state.dart';
import '../widgets/stamp_overlay.dart';

/// 撮影した静止画にスタンプと右下QR透かしを焼き込んでPNGバイト列を生成するサービス（Android / Web 共通）
class ImageComposer {
  const ImageComposer._();

  static const double _maxOutputLongSide = 1920.0;

  /// [rawBytes] の写真データと [stamp] を [viewportSize] と同じ画角・比率で合成し、
  /// 右下に WWW Shot + QR コードを焼き込んだ PNG バイト列を返す。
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

      // 右下に WWW Shot + 読み取れるサイズの QR コードを焼き込み
      _drawQrWatermark(canvas: canvas, outputSize: outputSize);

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
    final double blurSigma = fontSize * StampOverlay.blurSigmaRatio;

    final List<Shadow>? textShadows = stamp.hasShadow
        ? <Shadow>[
            Shadow(
              color: const Color(0x99000000),
              offset: Offset(
                fontSize * StampOverlay.shadowOffsetXRatio,
                fontSize * StampOverlay.shadowOffsetYRatio,
              ),
              blurRadius: fontSize * StampOverlay.shadowBlurRatio,
            ),
          ]
        : null;

    final TextPainter strokePainter = TextPainter(
      text: TextSpan(
        text: stamp.text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          height: 1.1,
          shadows: textShadows,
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
          shadows: stamp.hasStroke ? null : textShadows,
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

    if (stamp.hasBlur) {
      canvas.saveLayer(
        null,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: blurSigma,
            sigmaY: blurSigma,
          ),
      );
    }

    final Offset textOrigin = Offset(
      -fillPainter.width / 2,
      -fillPainter.height / 2,
    );
    if (stamp.hasStroke) {
      strokePainter.paint(canvas, textOrigin);
    }
    fillPainter.paint(canvas, textOrigin);

    if (stamp.hasBlur) {
      canvas.restore();
    }
    canvas.restore();
  }

  /// カメラ撮影フレームから指定のプレビュー相対座標の色を周辺平均で抽出する
  static Future<Color> pickColorAt({
    required Uint8List rawBytes,
    required Offset normalizedTap,
    required Size viewportSize,
    bool mirrorHorizontal = false,
  }) async {
    final ui.Codec codec = await ui.instantiateImageCodec(rawBytes);
    final ui.FrameInfo frameInfo = await codec.getNextFrame();
    final ui.Image srcImage = frameInfo.image;

    try {
      final ByteData? rgba = await srcImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (rgba == null) {
        throw StateError('画像のピクセル読み取りに失敗しました。');
      }

      final Size srcSize = Size(
        srcImage.width.toDouble(),
        srcImage.height.toDouble(),
      );
      final FittedSizes fitted = applyBoxFit(
        BoxFit.cover,
        srcSize,
        viewportSize,
      );
      final Rect srcRect = Alignment.center.inscribe(
        fitted.source,
        Offset.zero & srcSize,
      );

      final double nx = mirrorHorizontal
          ? (1.0 - normalizedTap.dx).clamp(0.0, 1.0)
          : normalizedTap.dx.clamp(0.0, 1.0);
      final double ny = normalizedTap.dy.clamp(0.0, 1.0);

      final int cx = (srcRect.left + nx * srcRect.width).round().clamp(
        0,
        srcImage.width - 1,
      );
      final int cy = (srcRect.top + ny * srcRect.height).round().clamp(
        0,
        srcImage.height - 1,
      );

      const int radius = 2;
      int sumR = 0;
      int sumG = 0;
      int sumB = 0;
      int count = 0;

      for (int dy = -radius; dy <= radius; dy++) {
        final int y = (cy + dy).clamp(0, srcImage.height - 1);
        for (int dx = -radius; dx <= radius; dx++) {
          final int x = (cx + dx).clamp(0, srcImage.width - 1);
          final int offset = (y * srcImage.width + x) * 4;
          sumR += rgba.getUint8(offset);
          sumG += rgba.getUint8(offset + 1);
          sumB += rgba.getUint8(offset + 2);
          count++;
        }
      }

      return Color.fromARGB(
        255,
        (sumR / count).round(),
        (sumG / count).round(),
        (sumB / count).round(),
      );
    } finally {
      srcImage.dispose();
    }
  }

  static void _drawQrWatermark({
    required Canvas canvas,
    required Size outputSize,
  }) {
    final double shortSide = math.min(outputSize.width, outputSize.height);
    final double qrSize = (shortSide * 0.16).clamp(116.0, 210.0);
    final double padding = (qrSize * 0.10).clamp(10.0, 20.0);
    final double labelGap = (qrSize * 0.06).clamp(6.0, 12.0);
    final double outerMargin = (shortSide * 0.025).clamp(16.0, 36.0);
    final double labelFontSize = (qrSize * 0.16).clamp(16.0, 30.0);

    final TextPainter labelPainter = TextPainter(
      text: TextSpan(
        text: kAppName,
        style: TextStyle(
          fontSize: labelFontSize,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF111111),
          letterSpacing: 0.5,
          height: 1.0,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();

    final double cardWidth = math.max(qrSize, labelPainter.width) + padding * 2;
    final double cardHeight =
        padding + labelPainter.height + labelGap + qrSize + padding;

    final Rect cardRect = Rect.fromLTWH(
      outputSize.width - outerMargin - cardWidth,
      outputSize.height - outerMargin - cardHeight,
      cardWidth,
      cardHeight,
    );

    // 読み取りやすさ優先の白背景カード（角丸＋控えめな枠線）
    final RRect cardRRect = RRect.fromRectAndRadius(
      cardRect,
      Radius.circular(padding * 0.9),
    );
    canvas.drawRRect(
      cardRRect,
      Paint()..color = const Color(0xF5FFFFFF),
    );
    canvas.drawRRect(
      cardRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0x33000000),
    );

    // 上部に "WWW Shot" ラベル
    final Offset labelOffset = Offset(
      cardRect.left + (cardWidth - labelPainter.width) / 2,
      cardRect.top + padding,
    );
    labelPainter.paint(canvas, labelOffset);

    // 下部に QR コード描画
    final QrPainter qrPainter = QrPainter(
      data: kAppUrl,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      gapless: true,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Color(0xFF000000),
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Color(0xFF000000),
      ),
    );

    canvas.save();
    canvas.translate(
      cardRect.left + (cardWidth - qrSize) / 2,
      cardRect.top + padding + labelPainter.height + labelGap,
    );
    qrPainter.paint(canvas, Size(qrSize, qrSize));
    canvas.restore();
  }
}
