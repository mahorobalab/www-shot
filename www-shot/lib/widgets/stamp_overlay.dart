import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/stamp_state.dart';

/// カメラプレビュー上でスタンプを描画するウィジェット
class StampOverlay extends StatelessWidget {
  const StampOverlay({
    super.key,
    required this.state,
    required this.viewportSize,
  });

  final StampState state;
  final Size viewportSize;

  /// プレビュー幅に対する基準フォントサイズ比率（合成処理と共有）
  static const double baseFontSizeRatio = 0.13;

  /// フォントサイズに対するフチドリ幅の比率（合成処理と共有）
  static const double strokeWidthRatio = 0.14;

  /// フォントサイズに対する「ちょっとだけぼかし」の sigma 比率（合成処理と共有）
  static const double blurSigmaRatio = 0.028;

  /// フォントサイズに対する「ちょっとだけ影」のパラメータ比率（合成処理と共有）
  static const double shadowOffsetXRatio = 0.04;
  static const double shadowOffsetYRatio = 0.05;
  static const double shadowBlurRatio = 0.09;

  @override
  Widget build(BuildContext context) {
    final double fontSize = viewportSize.width * baseFontSizeRatio;
    final double strokeWidth = fontSize * strokeWidthRatio;
    final double blurSigma = fontSize * blurSigmaRatio;

    final Offset position = Offset(
      state.normalizedOffset.dx * viewportSize.width,
      state.normalizedOffset.dy * viewportSize.height,
    );

    final List<Shadow>? textShadows = state.hasShadow
        ? <Shadow>[
            Shadow(
              color: const Color(0x99000000),
              offset: Offset(
                fontSize * shadowOffsetXRatio,
                fontSize * shadowOffsetYRatio,
              ),
              blurRadius: fontSize * shadowBlurRatio,
            ),
          ]
        : null;

    final TextStyle strokeStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      height: 1.1,
      shadows: textShadows,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = state.strokeColor,
    );

    final TextStyle fillStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      height: 1.1,
      shadows: state.hasStroke ? null : textShadows,
      color: state.fillColor,
    );

    Widget stampWidget = Stack(
      alignment: Alignment.center,
      children: <Widget>[
        if (state.hasStroke)
          Text(
            state.text,
            textAlign: TextAlign.center,
            style: strokeStyle,
          ),
        Text(
          state.text,
          textAlign: TextAlign.center,
          style: fillStyle,
        ),
      ],
    );

    if (state.hasBlur) {
      stampWidget = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: blurSigma,
          sigmaY: blurSigma,
        ),
        child: stampWidget,
      );
    }

    return Positioned(
      left: position.dx,
      top: position.dy,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Transform.rotate(
          angle: state.rotation,
          child: Transform.scale(
            scale: state.scale,
            child: IgnorePointer(child: stampWidget),
          ),
        ),
      ),
    );
  }
}
