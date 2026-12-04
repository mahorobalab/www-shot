import 'package:flutter_test/flutter_test.dart';
import 'package:www_shot/models/stamp_state.dart';

void main() {
  test('StampState has expected 5 presets and default value', () {
    expect(kStampPresets, <String>['笑', '(笑)', 'www', '草', '草生える']);

    const StampState initial = StampState();
    expect(initial.text, '(笑)');
    expect(initial.isLightText, isTrue);

    final StampState moved = initial.copyWith(
      text: '草生える',
      scale: 2.0,
      rotation: 0.5,
      isLightText: false,
    );
    expect(moved.text, '草生える');
    expect(moved.resetTransform().scale, 1.0);
    expect(moved.resetTransform().rotation, 0.0);
  });
}
