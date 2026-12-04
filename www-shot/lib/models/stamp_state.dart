import 'dart:ui';

/// 選択可能な定型スタンプ（5択固定）
const List<String> kStampPresets = <String>[
  '笑',
  '(笑)',
  'www',
  '草',
  '草生える',
];

/// スタンプの表示テキスト・位置・変形・配色の状態
class StampState {
  const StampState({
    this.text = '(笑)',
    this.normalizedOffset = const Offset(0.5, 0.5),
    this.scale = 1.0,
    this.rotation = 0.0,
    this.isLightText = true,
  });

  final String text;

  /// プレビュー領域に対する相対座標 (0.0..1.0)
  final Offset normalizedOffset;

  /// 拡大率 (0.4..4.0)
  final double scale;

  /// 回転角 (ラジアン)
  final double rotation;

  /// true: 白文字＋黒フチ / false: 黒文字＋白フチ
  final bool isLightText;

  Color get fillColor =>
      isLightText ? const Color(0xFFFFFFFF) : const Color(0xFF111111);

  Color get strokeColor =>
      isLightText ? const Color(0xFF111111) : const Color(0xFFFFFFFF);

  StampState copyWith({
    String? text,
    Offset? normalizedOffset,
    double? scale,
    double? rotation,
    bool? isLightText,
  }) {
    return StampState(
      text: text ?? this.text,
      normalizedOffset: normalizedOffset ?? this.normalizedOffset,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      isLightText: isLightText ?? this.isLightText,
    );
  }

  StampState resetTransform() {
    return copyWith(
      normalizedOffset: const Offset(0.5, 0.5),
      scale: 1.0,
      rotation: 0.0,
    );
  }
}
