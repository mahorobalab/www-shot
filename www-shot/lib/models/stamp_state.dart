import 'dart:ui';

/// 選択可能な定型スタンプ（5択固定）
const List<String> kStampPresets = <String>[
  '笑',
  '(笑)',
  'www',
  '草',
  '草生える',
];

const Color kDefaultLightTextColor = Color(0xFFFFFFFF);
const Color kDefaultDarkTextColor = Color(0xFF111111);

/// スタンプの表示テキスト・位置・変形・配色の状態
class StampState {
  const StampState({
    this.text = '(笑)',
    this.normalizedOffset = const Offset(0.5, 0.5),
    this.scale = 1.0,
    this.rotation = 0.0,
    this.textColor = kDefaultLightTextColor,
    this.hasStroke = true,
  });

  final String text;

  /// プレビュー領域に対する相対座標 (0.0..1.0)
  final Offset normalizedOffset;

  /// 拡大率 (0.4..4.0)
  final double scale;

  /// 回転角 (ラジアン)
  final double rotation;

  /// スタンプの文字色（白・黒プリセットまたはカメラからピックした任意色）
  final Color textColor;

  /// 縁取り（フチドリ）の有無
  final bool hasStroke;

  bool get isLightText => textColor.computeLuminance() > 0.5;

  Color get fillColor => textColor;

  /// 文字色の明るさに応じて見やすいフチ色を自動選択
  Color get strokeColor =>
      isLightText ? kDefaultDarkTextColor : kDefaultLightTextColor;

  StampState copyWith({
    String? text,
    Offset? normalizedOffset,
    double? scale,
    double? rotation,
    Color? textColor,
    bool? hasStroke,
  }) {
    return StampState(
      text: text ?? this.text,
      normalizedOffset: normalizedOffset ?? this.normalizedOffset,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      textColor: textColor ?? this.textColor,
      hasStroke: hasStroke ?? this.hasStroke,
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
