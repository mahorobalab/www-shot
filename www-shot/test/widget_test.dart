import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:www_shot/models/stamp_state.dart';

void main() {
  test('StampState has expected 5 presets, color, stroke, blur, and shadow', () {
    expect(kStampPresets, <String>['笑', '(笑)', 'www', '草', '草生える']);

    const StampState initial = StampState();
    expect(initial.text, '(笑)');
    expect(initial.isLightText, isTrue);
    expect(initial.hasStroke, isTrue);
    expect(initial.hasBlur, isFalse);
    expect(initial.hasShadow, isFalse);

    final StampState customized = initial.copyWith(
      text: '草生える',
      scale: 2.0,
      rotation: 0.5,
      textColor: const Color(0xFFD32F2F),
      hasStroke: false,
      hasBlur: true,
      hasShadow: true,
    );
    expect(customized.text, '草生える');
    expect(customized.hasStroke, isFalse);
    expect(customized.hasBlur, isTrue);
    expect(customized.hasShadow, isTrue);
    expect(customized.textColor, const Color(0xFFD32F2F));
    expect(customized.resetTransform().scale, 1.0);
    expect(customized.resetTransform().rotation, 0.0);
  });
}
