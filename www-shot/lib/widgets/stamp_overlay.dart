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

  @override
  Widget build(BuildContext context) {
    final double fontSize = viewportSize.width * baseFontSizeRatio;
    final double strokeWidth = fontSize * strokeWidthRatio;

    final Offset position = Offset(
      state.normalizedOffset.dx * viewportSize.width,
      state.normalizedOffset.dy * viewportSize.height,
    );

    final TextStyle strokeStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      height: 1.1,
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
      color: state.fillColor,
    );

    return Positioned(
      left: position.dx,
      top: position.dy,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Transform.rotate(
          angle: state.rotation,
          child: Transform.scale(
            scale: state.scale,
            child: IgnorePointer(
              child: Stack(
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}
