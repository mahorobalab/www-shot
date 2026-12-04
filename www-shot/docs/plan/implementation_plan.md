# WWW-Shot（表示名: `WWW Shot`）実装計画書

作成日: 2026-12-04

## 1. ゴール

- 街中で面白い看板などを見つけた瞬間にアプリを開き、`笑` / `(笑)` / `www` / `草` / `草生える` を重ねてパシャッと撮影・合成し、すぐシェアできる一発ネタカメラアプリ（Flutter製）の **MVP** を作成する。
- まずは **Android Studio で開いて Android Emulator 上で起動・動作確認できる状態** までを最短で構築する。

---

## 2. コンセプトとスコープ（引き算ルール）

### 今回実装する機能（MVP）
1. **起動 ＝ 即カメラ画面**
   - スプラッシュやメニュー画面を置かず、起動直後にカメラプレビュー＋画面中央にスタンプ（初期値：`(笑)`）を表示する。
   - カメラ権限が未許可の場合は権限リクエストおよび案内を表示する。
2. **5択スタンプのワンタップ切替**
   - 画面下部に `笑` / `(笑)` / `www` / `草` / `草生える` の5つのチップを横並び配置（スクロール不要・片手操作）。
3. **スタンプの自由配置**
   - 1本指ドラッグで移動、2本指ピンチで拡大縮小・回転（位置リセットボタンも小さく配置）。
   - 手ブレ補正・AR追従は行わず、「ズレたら撮り直す」前提の軽快な体験にする。
4. **文字色の白／黒トグル**
   - 背景の看板色に合わせて「白文字（黒フチ）」⇔「黒文字（白フチ）」をワンタップ切替。
5. **撮影＆合成（「生やす」ボタン）**
   - シャッターボタン押下で静止画を撮影し、撮影画像とスタンプ（位置・サイズ・角度・色）を1枚のPNG/JPEG画像に合成する。
   - ※ Androidのカメラプレビュー（Texture）は直接 `RepaintBoundary` でキャプチャすると黒画面になることがあるため、`takePicture()` で取得した静止画に `dart:ui` Canvas（または静止画表示＋オーバーレイの `RepaintBoundary`）で確実に焼き込む方式を採用する。
6. **撮影直後の確認画面（2択＋保存）**
   - 合成結果を即プレビュー表示。
   - **やり直し（×）**: 即座にカメラ画面へ戻る。
   - **シェア**: OS標準のシェアシート（X / LINE等）を開く。
   - **保存**: 端末のギャラリー（写真アプリ）へ保存する。

### 今回あえて入れない機能（スコープ外）
- 自由テキスト入力、フォント変更、細かいカラーピッカー
- ARトラッキング・リアルタイム手ブレ補正
- アプリ内ギャラリー・撮影履歴・設定画面・チュートリアル
- 多言語対応（日本語UI固定）
- iOS向けのビルド設定・署名（将来対応できるようパッケージ選定のみクロスプラットフォーム対応にする）

---

## 3. 技術構成

| 項目 | 選定内容 |
| :--- | :--- |
| フレームワーク | Flutter（検出環境: Flutter 3.35.3 / Dart 3.9.2） |
| プロジェクト配置 | `www-shot/`（既存の `docs/` を保持したまま Flutter プロジェクトを生成） |
| Dart パッケージ名 | `www_shot`（Dart規約によりハイフン不可のためスネークケース） |
| Android アプリ表示名 | `WWW Shot`（ホーム画面アイコン下の名前） |
| Application ID（仮） | `com.example.www_shot`（ストア公開時に固有IDへ変更） |
| ターゲットOS（初期） | Android（minSdk 21以上 / Android Studio + Emulator で動作確認） |

### 使用パッケージ（最小限）
- `camera`: カメラプレビュー・静止画撮影
- `share_plus`: OS標準シェアシート連携
- `path_provider`: 合成画像の一時ファイル書き出し
- `gal`: 端末ギャラリーへの画像保存（Scoped Storage対応）

---

## 4. ディレクトリ構成案

```text
www-shot/
├── android/                  # Android設定（AndroidManifest.xmlにCAMERA権限、表示名 "www"）
├── docs/                     # 既存のドキュメント（note / plan）
├── lib/
│   ├── main.dart             # エントリポイント・テーマ設定
│   ├── models/
│   │   └── stamp_state.dart  # スタンプ種類・位置・拡大率・角度・色の状態
│   ├── screens/
│   │   ├── camera_screen.dart   # 起動即カメラ画面＋スタンプ操作＋シャッター
│   │   └── preview_screen.dart  # 撮影直後の合成プレビュー＋やり直し/保存/シェア
│   ├── services/
│   │   └── image_composer.dart  # 撮影画像とスタンプの合成処理
│   └── widgets/
│       └── stamp_overlay.dart   # フチドリ付きスタンプ描画ウィジェット
└── pubspec.yaml
```

---

## 5. 実装ステップ

### Step 1: Flutter プロジェクト初期化 & Android 設定
- `www-shot/` ディレクトリに `flutter create --project-name www_shot --platforms=android .` でプロジェクトを作成（既存 `docs/` は維持）。
- `pubspec.yaml` に `camera`, `share_plus`, `path_provider`, `gal` を追加して `flutter pub get`。
- `android/app/src/main/AndroidManifest.xml` に `CAMERA` 権限追加、アプリラベルを `WWW Shot` に変更。
- `android/app/build.gradle.kts`（または `build.gradle`）の `minSdk` が 21 以上であることを確認。

### Step 2: MVP 機能実装
- `stamp_state.dart`: 5択スタンプ定義（`笑`, `(笑)`, `www`, `草`, `草生える`）と変形状態管理。
- `stamp_overlay.dart`: 白黒フチドリ付きテキスト描画。
- `camera_screen.dart`:
  - カメラ初期化・プレビュー表示（エミュレータでカメラが無い／権限拒否時のフォールバック表示も用意）。
  - ドラッグ移動・ピンチ拡大縮小/回転のジェスチャー操作。
  - 下部5択チップ、色反転トグル、「生やす」シャッターボタン。
- `image_composer.dart`: 撮影写真＋スタンプの1枚画像合成処理。
- `preview_screen.dart`: 合成結果の確認、`やり直し` / `保存` / `シェア` ボタン。

### Step 3: ビルド & 静的解析チェック
- `flutter analyze` でエラー・警告ゼロを確認。
- `flutter build apk --debug` で Android ビルドが通ることを確認。

### Step 4: Android Studio & Android Emulator での起動確認
現在の環境チェック結果より、起動前に以下2点が必要です：
1. **Android SDK ライセンス承諾**: `flutter doctor --android-licenses` が未承諾のため実行。
2. **Android Emulator (AVD) の作成**: 現在 AVD が 0 件のため、Android Studio の **Device Manager**（または CLI）でエミュレータを1台作成（仮想カメラ有効）。
3. **Android Studio で `www-shot` フォルダを開いて実行**（または `flutter run`）。

---

## 6. 確認したい点（齟齬チェック）

以下の点に問題や変更希望がなければ、このまま Step 1 から実装を進めます。

1. **プロジェクト配置**: 既存の `www-shot/` 直下に Flutter プロジェクト（`lib/`, `android/`, `pubspec.yaml` 等）を直接展開してよいか？（`docs/` はそのまま残ります）
2. **アプリ表示名 / 5択スタンプ**: ホーム画面表示名 `www`、スタンプは `笑` / `(笑)` / `www` / `草` / `草生える` の5種で問題ないか？
3. **撮影後のアクション**: 「やり直し」「シェア」「ギャラリー保存」の3つでよいか？（シェアのみ／保存も必須など希望があれば調整します）
4. **Android Emulator 準備**: AVD作成やライセンス承諾は、実装後に手順をご案内する形（またはコマンド実行）で進めてよいか？
