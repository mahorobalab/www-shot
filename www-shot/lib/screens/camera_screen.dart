import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../constants.dart';
import '../models/stamp_state.dart';
import '../services/image_composer.dart';
import '../services/pwa_installer.dart';
import '../widgets/qr_watermark_overlay.dart';
import '../widgets/stamp_overlay.dart';
import 'preview_screen.dart';

/// 起動即カメラ画面：スタンプ配置・5択切替・撮影合成（Android / Web 対応）
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = <CameraDescription>[];
  int _selectedCameraIndex = 0;
  CameraController? _controller;
  bool _isInitializing = true;
  bool _isCapturing = false;
  bool _isPickingColor = false;
  bool _isSamplingColor = false;
  String? _errorMessage;

  StampState _stamp = const StampState();

  // ジェスチャー操作の基準値
  Offset _gestureStartFocalPoint = Offset.zero;
  Offset _gestureStartNormalizedOffset = const Offset(0.5, 0.5);
  double _gestureStartScale = 1.0;
  double _gestureStartRotation = 0.0;

  // プレビュー領域の描画サイズ（合成時の座標一致に使用）
  Size _viewportSize = Size.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCameras();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kIsWeb) return;
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    if (state == AppLifecycleState.inactive) {
      controller.dispose();
      _controller = null;
    } else if (state == AppLifecycleState.resumed) {
      if (_cameras.isNotEmpty) {
        _startCamera(_cameras[_selectedCameraIndex]);
      } else {
        _initCameras();
      }
    }
  }

  Future<void> _initCameras() async {
    setState(() {
      _isInitializing = true;
      _errorMessage = null;
    });

    try {
      final List<CameraDescription> cameras = await availableCameras();
      if (!mounted) return;

      if (cameras.isEmpty) {
        setState(() {
          _isInitializing = false;
          _errorMessage = '利用可能なカメラが見つかりませんでした。';
        });
        return;
      }

      // 背面カメラを優先選択
      final int backIndex = cameras.indexWhere(
        (CameraDescription c) => c.lensDirection == CameraLensDirection.back,
      );
      _cameras = cameras;
      _selectedCameraIndex = backIndex >= 0 ? backIndex : 0;

      await _startCamera(_cameras[_selectedCameraIndex]);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = _formatCameraError(e);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = 'カメラの起動に失敗しました: $e';
      });
    }
  }

  Future<void> _startCamera(CameraDescription description) async {
    final CameraController? previous = _controller;
    _controller = null;
    await previous?.dispose();

    final CameraController nextController = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await nextController.initialize();
      if (!mounted) {
        await nextController.dispose();
        return;
      }
      setState(() {
        _controller = nextController;
        _isInitializing = false;
        _errorMessage = null;
      });
    } on CameraException catch (e) {
      await nextController.dispose();
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = _formatCameraError(e);
      });
    }
  }

  String _formatCameraError(CameraException e) {
    if (e.code == 'CameraAccessDenied' ||
        e.code == 'CameraAccessDeniedWithoutPrompt' ||
        e.code == 'CameraAccessRestricted' ||
        e.code == 'cameraPermission') {
      return 'カメラの使用権限が許可されていません。\nブラウザまたは端末の設定からカメラ権限を許可して再試行してください。';
    }
    return 'カメラエラー (${e.code}): ${e.description ?? '起動できませんでした'}';
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isCapturing) return;
    setState(() {
      _isInitializing = true;
      _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    });
    await _startCamera(_cameras[_selectedCameraIndex]);
  }

  void _onScaleStart(ScaleStartDetails details) {
    if (_isPickingColor) return;
    _gestureStartFocalPoint = details.focalPoint;
    _gestureStartNormalizedOffset = _stamp.normalizedOffset;
    _gestureStartScale = _stamp.scale;
    _gestureStartRotation = _stamp.rotation;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_isPickingColor || _viewportSize.isEmpty) return;

    final Offset delta = details.focalPoint - _gestureStartFocalPoint;
    final double nextX =
        (_gestureStartNormalizedOffset.dx + delta.dx / _viewportSize.width)
            .clamp(0.05, 0.95);
    final double nextY =
        (_gestureStartNormalizedOffset.dy + delta.dy / _viewportSize.height)
            .clamp(0.05, 0.95);

    final double nextScale = (_gestureStartScale * details.scale).clamp(
      0.4,
      4.0,
    );
    final double nextRotation = _gestureStartRotation + details.rotation;

    setState(() {
      _stamp = _stamp.copyWith(
        normalizedOffset: Offset(nextX, nextY),
        scale: nextScale,
        rotation: nextRotation,
      );
    });
  }

  Future<void> _pickColorFromTap(TapUpDetails details) async {
    final CameraController? controller = _controller;
    if (!_isPickingColor ||
        _isSamplingColor ||
        _isCapturing ||
        controller == null ||
        !controller.value.isInitialized ||
        _viewportSize.isEmpty) {
      return;
    }

    setState(() => _isSamplingColor = true);

    try {
      final XFile shot = await controller.takePicture();
      final Uint8List rawBytes = await shot.readAsBytes();
      final bool isFront =
          !kIsWeb &&
          controller.description.lensDirection == CameraLensDirection.front;

      final Offset normalizedTap = Offset(
        (details.localPosition.dx / _viewportSize.width).clamp(0.0, 1.0),
        (details.localPosition.dy / _viewportSize.height).clamp(0.0, 1.0),
      );

      final Color picked = await ImageComposer.pickColorAt(
        rawBytes: rawBytes,
        normalizedTap: normalizedTap,
        viewportSize: _viewportSize,
        mirrorHorizontal: isFront,
      );

      if (!mounted) return;
      setState(() {
        _stamp = _stamp.copyWith(textColor: picked);
        _isPickingColor = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('色の取得に失敗しました: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSamplingColor = false);
      }
    }
  }

  void _toggleWhiteBlackColor() {
    setState(() {
      final Color nextColor = _stamp.textColor == kDefaultLightTextColor
          ? kDefaultDarkTextColor
          : kDefaultLightTextColor;
      _stamp = _stamp.copyWith(textColor: nextColor);
      _isPickingColor = false;
    });
  }

  Future<void> _captureAndCompose() async {
    final CameraController? controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing ||
        _viewportSize.isEmpty) {
      return;
    }

    setState(() => _isCapturing = true);

    try {
      final XFile shot = await controller.takePicture();
      final Uint8List rawBytes = await shot.readAsBytes();

      final bool isFront =
          !kIsWeb &&
          controller.description.lensDirection == CameraLensDirection.front;

      final Uint8List composedBytes = await ImageComposer.compose(
        rawBytes: rawBytes,
        stamp: _stamp,
        viewportSize: _viewportSize,
        mirrorHorizontal: isFront,
      );

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PreviewScreen(imageBytes: composedBytes),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('撮影・合成に失敗しました: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  Future<void> _handleInstall() async {
    final PwaInstallResult result = await PwaInstaller.promptInstall();
    if (!mounted) return;

    switch (result) {
      case PwaInstallResult.accepted:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('インストールを開始しました！'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      case PwaInstallResult.dismissed:
        break;
      case PwaInstallResult.alreadyInstalled:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('すでにアプリとしてインストール済みです！'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      case PwaInstallResult.unavailable:
        await showDialog<void>(
          context: context,
          builder: (BuildContext dialogContext) {
            return AlertDialog(
              backgroundColor: const Color(0xFF18181B),
              title: const Text('アプリをインストール'),
              content: const Text(
                'お使いのブラウザメニューからホーム画面に追加できます。\n\n'
                '• iPhone (Safari): 下部の共有ボタン →「ホーム画面に追加」\n'
                '• Android / PC (Chrome・Edge): アドレスバーのインストールアイコン、またはメニュー →「アプリをインストール」',
              ),
              actions: <Widget>[
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('閉じる'),
                ),
              ],
            );
          },
        );
    }
  }

  Future<void> _showQrDialog() async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: const Color(0xFF18181B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(
                  kAppName,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF22C55E),
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'カメラで読み取ってすぐ使える！',
                  style: TextStyle(fontSize: 13, color: Colors.white70),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: QrImageView(
                    data: kAppUrl,
                    version: QrVersions.auto,
                    size: 240,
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
                ),
                const SizedBox(height: 12),
                const SelectableText(
                  kAppUrl,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.white60),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(text: kAppUrl),
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('URLをコピーしました！'),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('コピー'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white38),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF22C55E),
                          foregroundColor: Colors.black,
                        ),
                        child: const Text('閉じる'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showLicenseDialog() async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF18181B),
          title: const Text('ライセンス・クレジット'),
          content: const SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'アイコン素材 (Flaticon)',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 8),
                SelectableText(
                  '• QR code icons created by Creative Stall - Flaticon\n'
                  '  https://www.flaticon.com/free-icon/qr-code_798387',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                SizedBox(height: 8),
                SelectableText(
                  '• Download icons created by Pixel perfect - Flaticon\n'
                  '  https://www.flaticon.com/free-icon/download_724933',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                SizedBox(height: 8),
                SelectableText(
                  '• Color picker icon - Flaticon\n'
                  '  https://www.flaticon.com/free-icon/color-picker_10075352',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                SizedBox(height: 8),
                SelectableText(
                  '• Corner (Edge) icon - Flaticon\n'
                  '  https://www.flaticon.com/free-icon/corner_3766266',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                SizedBox(height: 8),
                SelectableText(
                  '• Blur icon - Flaticon\n'
                  '  https://www.flaticon.com/free-icon/blur_565769',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                SizedBox(height: 8),
                SelectableText(
                  '• Shadow icon - Flaticon\n'
                  '  https://www.flaticon.com/free-icon/shadow_18942563',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                showLicensePage(context: context, applicationName: kAppName);
              },
              child: const Text('OSSライセンス'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF22C55E),
                foregroundColor: Colors.black,
              ),
              child: const Text('閉じる'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // カメラプレビュー＋スタンプ配置エリア
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LayoutBuilder(
                    builder:
                        (BuildContext context, BoxConstraints constraints) {
                          _viewportSize = constraints.biggest;
                          return Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              _buildCameraView(),
                              // ドラッグ・ピンチ拡大縮小・回転、またはスポイトタップの操作レイヤー
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapUp: _isPickingColor
                                    ? _pickColorFromTap
                                    : null,
                                onScaleStart: _onScaleStart,
                                onScaleUpdate: _onScaleUpdate,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    StampOverlay(
                                      state: _stamp,
                                      viewportSize: _viewportSize,
                                    ),
                                    QrWatermarkOverlay(
                                      viewportSize: _viewportSize,
                                    ),
                                  ],
                                ),
                              ),
                              // スポイトモード案内バナー
                              if (_isPickingColor)
                                Positioned(
                                  top: 62,
                                  left: 16,
                                  right: 16,
                                  child: IgnorePointer(
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: const Color(0xFF22C55E),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            if (_isSamplingColor)
                                              const SizedBox(
                                                width: 14,
                                                height: 14,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Color(0xFF22C55E),
                                                    ),
                                              )
                                            else
                                              Image.asset(
                                                'assets/icons/color_picker.png',
                                                width: 16,
                                                height: 16,
                                                color: const Color(0xFF22C55E),
                                              ),
                                            const SizedBox(width: 6),
                                            Text(
                                              _isSamplingColor
                                                  ? '色を取得中...'
                                                  : '拾いたい場所をタップ',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              // 上部ツールバー（リセット / スポイト / 縁ありなし / 白黒切替 / カメラ切替）
                              Positioned(
                                top: 12,
                                left: 12,
                                right: 12,
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    _CircleIconButton(
                                      tooltip: '位置リセット',
                                      icon: Icons.center_focus_strong,
                                      onPressed: () {
                                        setState(() {
                                          _stamp = _stamp.resetTransform();
                                        });
                                      },
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        _CircleIconButton(
                                          tooltip: _isPickingColor
                                              ? 'スポイト解除'
                                              : '画面から色を拾う',
                                          assetPath:
                                              'assets/icons/color_picker.png',
                                          isActive: _isPickingColor,
                                          onPressed: () {
                                            setState(() {
                                              _isPickingColor =
                                                  !_isPickingColor;
                                            });
                                          },
                                        ),
                                        const SizedBox(width: 6),
                                        _CircleIconButton(
                                          tooltip: _stamp.hasStroke
                                              ? '縁あり（タップでOFF）'
                                              : '縁なし（タップでON）',
                                          assetPath: 'assets/icons/edge.png',
                                          isDimmed: !_stamp.hasStroke,
                                          onPressed: () {
                                            setState(() {
                                              _stamp = _stamp.copyWith(
                                                hasStroke: !_stamp.hasStroke,
                                              );
                                            });
                                          },
                                        ),
                                        const SizedBox(width: 6),
                                        _CircleIconButton(
                                          tooltip: _stamp.hasBlur
                                              ? 'ぼかしON（タップでOFF）'
                                              : 'ぼかしOFF（タップでON）',
                                          assetPath: 'assets/icons/blur.png',
                                          isDimmed: !_stamp.hasBlur,
                                          onPressed: () {
                                            setState(() {
                                              _stamp = _stamp.copyWith(
                                                hasBlur: !_stamp.hasBlur,
                                              );
                                            });
                                          },
                                        ),
                                        const SizedBox(width: 6),
                                        _CircleIconButton(
                                          tooltip: _stamp.hasShadow
                                              ? '影ON（タップでOFF）'
                                              : '影OFF（タップでON）',
                                          assetPath: 'assets/icons/shadow.png',
                                          isDimmed: !_stamp.hasShadow,
                                          onPressed: () {
                                            setState(() {
                                              _stamp = _stamp.copyWith(
                                                hasShadow: !_stamp.hasShadow,
                                              );
                                            });
                                          },
                                        ),
                                        const SizedBox(width: 6),
                                        _ColorToggleButton(
                                          textColor: _stamp.textColor,
                                          strokeColor: _stamp.strokeColor,
                                          onPressed: _toggleWhiteBlackColor,
                                        ),
                                        if (_cameras.length > 1) ...<Widget>[
                                          const SizedBox(width: 6),
                                          _CircleIconButton(
                                            tooltip: 'カメラ切替',
                                            icon: Icons.cameraswitch_outlined,
                                            onPressed: _switchCamera,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                  ),
                ),
              ),
            ),

            // 下部コントロール（5択スタンプ＋「生やす」シャッター）
            _buildBottomControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraView() {
    if (_isInitializing) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFF22C55E)),
        ),
      );
    }

    if (_errorMessage != null ||
        _controller == null ||
        !_controller!.value.isInitialized) {
      return ColoredBox(
        color: const Color(0xFF18181B),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.videocam_off_outlined,
                  color: Colors.white54,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  _errorMessage ?? 'カメラを初期化できませんでした。',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _initCameras,
                  icon: const Icon(Icons.refresh),
                  label: const Text('再試行'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final CameraController controller = _controller!;
    final Size? previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return CameraPreview(controller);
    }

    // Web はそのままの縦横比、Android 縦持ち時は横長センサーの previewSize を反転
    final double previewWidth = kIsWeb ? previewSize.width : previewSize.height;
    final double previewHeight = kIsWeb
        ? previewSize.height
        : previewSize.width;

    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: previewWidth,
          height: previewHeight,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  Widget _buildBottomControls() {
    final bool canCapture =
        !_isCapturing &&
        _controller != null &&
        _controller!.value.isInitialized;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // 5択スタンプ（スクロールなし横並び）
          Row(
            children: kStampPresets.map((String label) {
              final bool isSelected = _stamp.text == label;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Material(
                    color: isSelected
                        ? const Color(0xFF22C55E)
                        : const Color(0xFF27272A),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() {
                          _stamp = _stamp.copyWith(text: label);
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              label,
                              maxLines: 1,
                              style: TextStyle(
                                color: isSelected ? Colors.black : Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),

          // アクション行（左: インストール / 中央: 生やす / 右: QR / 右下: ⓘ）
          SizedBox(
            height: 58,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _SideActionButton(
                      assetPath: 'assets/icons/download.png',
                      label: 'インストール',
                      onPressed: _handleInstall,
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 148,
                      height: 58,
                      child: FilledButton(
                        onPressed: canCapture ? _captureAndCompose : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF22C55E),
                          foregroundColor: Colors.black,
                          disabledBackgroundColor: Colors.white24,
                          shape: const StadiumBorder(),
                        ),
                        child: _isCapturing
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.black,
                                ),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(Icons.camera_alt, size: 22),
                                  SizedBox(width: 6),
                                  Text(
                                    '生やす',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _SideActionButton(
                      assetPath: 'assets/icons/qr_code.png',
                      label: 'QR',
                      onPressed: _showQrDialog,
                    ),
                  ],
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Tooltip(
                    message: 'ライセンス情報',
                    child: InkResponse(
                      onTap: _showLicenseDialog,
                      radius: 20,
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.info_outline,
                          color: Colors.white54,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    this.icon,
    this.assetPath,
    required this.tooltip,
    required this.onPressed,
    this.isActive = false,
    this.isDimmed = false,
  }) : assert(icon != null || assetPath != null);

  final IconData? icon;
  final String? assetPath;
  final String tooltip;
  final VoidCallback onPressed;
  final bool isActive;
  final bool isDimmed;

  @override
  Widget build(BuildContext context) {
    final Color background = isActive
        ? const Color(0xFF22C55E)
        : isDimmed
        ? Colors.black38
        : Colors.black54;
    final Color foreground = isActive
        ? Colors.black
        : isDimmed
        ? Colors.white38
        : Colors.white;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: onPressed,
          constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
          padding: const EdgeInsets.all(8),
          icon: assetPath != null
              ? Image.asset(
                  assetPath!,
                  width: 19,
                  height: 19,
                  color: foreground,
                  filterQuality: FilterQuality.medium,
                )
              : Icon(
                  icon,
                  color: foreground,
                  size: 19,
                ),
        ),
      ),
    );
  }
}

class _ColorToggleButton extends StatelessWidget {
  const _ColorToggleButton({
    required this.textColor,
    required this.strokeColor,
    required this.onPressed,
  });

  final Color textColor;
  final Color strokeColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final String label = textColor == kDefaultLightTextColor
        ? '白'
        : textColor == kDefaultDarkTextColor
        ? '黒'
        : '拾色';

    return Tooltip(
      message: '白／黒を切替',
      child: Material(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: textColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: strokeColor,
                      width: 2,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SideActionButton extends StatelessWidget {
  const _SideActionButton({
    required this.assetPath,
    required this.label,
    required this.onPressed,
  });

  final String assetPath;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66,
      height: 58,
      child: Material(
        color: const Color(0xFF27272A),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Image.asset(
                  assetPath,
                  width: 20,
                  height: 20,
                  color: Colors.white,
                  filterQuality: FilterQuality.medium,
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
