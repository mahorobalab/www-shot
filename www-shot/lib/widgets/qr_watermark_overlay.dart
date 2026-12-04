import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../constants.dart';

/// カメラプレビュー右下に常時表示する WWW Shot + QR コード透かし（合成結果と同比率）
class QrWatermarkOverlay extends StatelessWidget {
  const QrWatermarkOverlay({
    super.key,
    required this.viewportSize,
  });

  final Size viewportSize;

  @override
  Widget build(BuildContext context) {
    if (viewportSize.isEmpty) {
      return const SizedBox.shrink();
    }

    final double shortSide = math.min(viewportSize.width, viewportSize.height);
    final double qrSize = (shortSide * 0.16).clamp(48.0, 120.0);
    final double padding = (qrSize * 0.10).clamp(4.0, 12.0);
    final double labelGap = (qrSize * 0.06).clamp(2.0, 6.0);
    final double outerMargin = (shortSide * 0.025).clamp(8.0, 20.0);
    final double labelFontSize = (qrSize * 0.16).clamp(9.0, 18.0);

    return Positioned(
      right: outerMargin,
      bottom: outerMargin,
      child: IgnorePointer(
        child: Container(
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(padding * 0.9),
            border: Border.all(
              color: const Color(0x33000000),
              width: 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                kAppName,
                style: TextStyle(
                  fontSize: labelFontSize,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF111111),
                  letterSpacing: 0.4,
                  height: 1.0,
                ),
              ),
              SizedBox(height: labelGap),
              QrImageView(
                data: kAppUrl,
                version: QrVersions.auto,
                errorCorrectionLevel: QrErrorCorrectLevel.M,
                size: qrSize,
                padding: EdgeInsets.zero,
                gapless: true,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Colors.black,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Colors.black,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
