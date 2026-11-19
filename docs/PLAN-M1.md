# M1 実装プラン：ComicsViewer2 の v1 閲覧機能

- 対象 SPEC：`docs/SPEC.md` v0.3（§2 スコープ、§4 機能仕様、§5 非機能要件、§6 データ、§7 受け入れ条件、§9.1 U-2）
- 前提：macOS 14 以降、Swift 6、SwiftUI 中心＋必要な箇所だけ AppKit。Xcode 27.2 / Swift 6.4.2 / macOS 27.2.1 / arm64 の環境を確認済み（プロジェクトのビルド確認は M1-1）。xcodegen 2.46.0 導入済み
- ビルド／テスト：`xcodegen generate` → `xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 build` / `test`（M1-1 で実行確認して確定）
- 依存：ZIPFoundation 0.9.20（0.9 系の最新タグを確認済み）。SPM の `exactVersion` で固定
- 作成日：2026-11-19
- 状態：M1-6 完了（VoiceOver の実読み上げのみユーザー確認待ち）
- 作業ブランチ：`m1`（`main` から作成）
- 参考：`docs/SPEC.md`、`AGENTS.md`、既存プロジェクト madobe の `docs/PLAN-M8.md`（章立ての参考）

---

## 1. ゴールと受け入れ

M1 は、SPEC v0.3 の v1 スコープをローカルで動かす最小完成形とする。単に土台を作るのではなく、アーカイブを開き、見開きで読み、前回の続きから再開できるところまでを M1 の範囲とする。

M1 の受け入れは SPEC §7 の #1〜#23 を対象とする。GUI の体感、VoiceOver、TCC の確認など、自動化できないものは「ユーザー確認待ち」として `docs/MEASURE-M1.md` に記録する。

| SPEC # | 受け入れ内容 | 主な段階 | 確認方法 |
| --- | --- | --- | --- |
| 1 | ローカルビルド、Bundle ID、テストターゲット、Apple Silicon 起動、最終ビルド前の Universal 2 | M1-1 / M1-6 | xcodebuild、plist 確認、手動起動 |
| 2 | タイトルが `ComicsViewer2 - <アーカイブの絶対パス><ページのアーカイブ内パス>` | M1-4 | 手動 |
| 3 | 全エントリ（サブディレクトリ含む）の辞書順、ネスト挿入、深さ 4、`.cbz` 非再帰 | M1-2 / M1-3 | 自動テスト、手動 |
| 4 | 縦長 2 ページの見開き（現在ページ右、次ページ左） | M1-4 | 自動テスト、手動 |
| 5 | 横長・正方形・最終ページは単独 | M1-4 | 自動テスト、手動 |
| 6 | 左半分クリックで次、右半分クリックで前 | M1-4 | 手動 |
| 7 | ← / → で 1 ページ、↑ / ↓ でページセット、端で停止 | M1-4 | 自動テスト、手動 |
| 8 | スライダー 180°、右端=1 ページ、左端=最終、ページ番号は右 | M1-4 | 手動 |
| 9 | 未オープン時はスライダー無効、「— / —」 | M1-4 | 手動 |
| 10 | 最近 20 件、重複は先頭、絶対パス表示、21 件目で最古を削除 | M1-5 | 自動テスト、手動 |
| 11 | Delete All で履歴とページ位置を削除し、再起動後も復活しない | M1-5 | 自動テスト、手動 |
| 12 | ページ位置の復元、範囲外は 1 ページ目 | M1-5 | 自動テスト、手動 |
| 13 | ウインドウ位置・サイズの復元、画面外は可視領域へ補正 | M1-5 | 自動テスト、手動 |
| 14 | 壊れた zip / ZIP でない / 画像なしのエラー、直前の表示維持 | M1-3 / M1-6 | 自動テスト、手動 |
| 15 | 壊れたネスト zip を読み飛ばす | M1-3 | 自動テスト |
| 16 | ページデコード失敗でも落ちず、ステータス表示して継続 | M1-3 / M1-6 | 自動テスト、手動 |
| 17 | CP932 名と UTF-8 フラグ付き名の両方が正しく並ぶ | M1-2 / M1-3 | 自動テスト |
| 18 | 6000 × 9000 JPEG のメモリ目標、ページ移動目標、Retina | M1-2 / M1-4 / M1-6 | 計測、手動 |
| 19 | 日本語 / 英語の UI | M1-6 | 手動 |
| 20 | VoiceOver ラベル、キーボードだけで閲覧 | M1-6 | 手動（ユーザー確認待ち） |
| 21 | ネットワーク通信なし、利用者ファイルを書き換えない | M1-1 / M1-6 | コードレビュー、手動 |
| 22 | 破損 10 種でクラッシュせず、100 回の開閉でリークなし | M1-6 | 自動テスト、計測 |
| 23 | ImageIO 対応形式、未知拡張子の sniff、アニメーションは 1 コマ目 | M1-3 / M1-6 | 自動テスト（jpg）、手動（他形式） |

非機能の受け入れ：

- `xcodegen generate`、ビルド、テストが通る。
- 外部依存は ZIPFoundation だけ。App Sandbox 無効、署名・公証・配布なし。
- 性能・メモリの目標は SPEC §5 の値を維持する（起動 1.5 秒、200 MB / 100 ページの 1 ページ目まで 2 秒、ページ移動 p95 150 ms、常駐 250 MB / ピーク 400 MB）。
- `docs/MEASURE-M1.md` に実測値と未確認項目を記録する。
- 既存の旧 Qt リポジトリを変更しない。

## 2. このプランで決めたこと

### 2.1 プロジェクト生成方式の比較

| 方式 | 長所 | 短所 | 判定 |
| --- | --- | --- | --- |
| `project.yml` + xcodegen | 宣言的で再生成可能。pbxproj を手編集しない。差分レビューがしやすい。madobe と同じ方式。xcodegen 2.46.0 が導入済み | 開発環境に Homebrew の追加ツールが必要。生成された `.xcodeproj` がないと xcodebuild できない。`Package.resolved` が `.xcodeproj` 内にできる | **採用** |
| `.xcodeproj` を手で作成・コミット | 追加ツール不要。生成物がそのままビルドできる | pbxproj の手編集は壊れやすい。設定の意図がレビューしにくい。マージ衝突が起きやすい | 不採用 |
| xcodegen + 生成物もコミット | 追加ツールなしでもビルドでき、`Package.resolved` も追跡できる | `project.yml` と `.xcodeproj` の二重管理になり、再生成のたびに差分が出る | 予備案（承認されれば切替） |

採用する形：

- `project.yml` を唯一の正とし、`ComicsViewer2.xcodeproj` は生成物として `.gitignore` に入れる。
- ビルド前に `xcodegen generate` を実行する。M1-1 で `AGENTS.md` のビルド手順にこの前提を追記する（承認済み）。
- 依存の固定は `project.yml` の `exactVersion: 0.9.20` を正とする。`Package.resolved` は `.xcodeproj` 内の生成物のためコミットしない。SPEC U-2 は v0.4 で同じ表現に修正済み。
- app / test / bench のうち、ZIPFoundation を直接使うターゲット（app、test、bench）には SPM の product 依存を明示する。test はフィクスチャ生成、bench はスパイクと計測で使う。

### 2.2 決定一覧

| 項目 | 決定 | 根拠 |
| --- | --- | --- |
| ターゲット構成 | `ComicsViewer2`（app）、`ComicsViewer2Tests`（unit）、`ComicsViewer2Bench`（tool）。UI テストは M1 では作らない | M1-2 のスパイクと M1-6 の計測を同じコードで再現するため。UI テストは費用対効果が低く、GUI は手動確認にする |
| コアの共有 | `ComicsViewer2/Core`（Archive / Imaging / Model / Navigation / Settings）を app / test / bench で共有する。フレームワークターゲットは作らない | UI 非依存のロジックを保ちつつ、ターゲットを増やしすぎない。SPEC §5 の「UI から分離してテスト可能」を満たす |
| 最低 OS / Swift | macOS 14.0、Swift 6.0 言語モード（コンパイラは 6.4.2）、開発は arm64。最終ビルド前に Universal 2 を検証 | SPEC §5、§9.1 U-13。Xcode 27.2 で確認 |
| 依存 | ZIPFoundation を SPM で `exactVersion: 0.9.20`。0.9 系の最新タグを確認済み。M1-2 のスパイクで問題が出た場合だけ、その場で止めて相談する | SPEC U-2。自前 ZIP パーサーを持たない |
| 署名 / Sandbox | `CODE_SIGN_STYLE=Manual`、`CODE_SIGN_IDENTITY="-"`、`ENABLE_HARDENED_RUNTIME=NO`、`ENABLE_APP_SANDBOX=NO`、entitlements なし | ローカル専用で配布しない。SPEC §5 / U-1 |
| 画面 | SwiftUI の単一 `Window`。`ViewerRootView` を `PageCanvasView`、`PageSliderView`、`StatusBarView` に分割する | SPEC §4.2.1。状態と表示の責務を分ける |
| AppKit の範囲 | `NSOpenPanel`、メニューコマンド、矢印キーのローカルモニタ、クリックの NSView、ウインドウ枠の取得・復元、About/Quit の標準メニュー | SPEC §4.2。QML の FocusScope 相当を確実にし、ダブルクリック無効を実装する |
| ページ描画 | `CGImageSourceCreateThumbnailAtIndex` で表示サイズにダウンサンプルし、`CGImage` を SwiftUI の `Image(decorative:scale:)` に渡す。見開きは `CGContext` で上端揃え・背景塗りで合成する | Retina、メモリ削減、EXIF Orientation、アニメーション 1 コマ目、SPEC §4.3.4 / §4.3.5 |
| ページ寸法 | 見開き判定に必要な寸法だけを遅延取得し、`PageMetricsStore` にキャッシュする。エントリ先頭 256 KiB のストリーム展開でヘッダを読み、読めない形式だけ上限内で全体を読む | 起動時に全画像をデコードしない。SPEC §4.3.5 の都度判定 |
| 画像キャッシュ | 現在ページセット（最大 2 枚）と次のページ 1 枚、最大 3 枚 / 128 MiB。表示サイズのバケットが変わったら再デコードする | SPEC U-12、メモリ目標 |
| ネスト zip | ページは「サブ zip のチェーン + 最終エントリ」で表す。`NestedArchiveCache` は LRU 2 件 / 64 MiB。上限超過分は都度展開する | 深さ 4、メモリ上限、再展開コストのバランス |
| スライダー | SwiftUI `Slider` を `.rotationEffect(.degrees(180))` で表示し、値は 1〜N、ページ番号は右側に置く。N=1 のときは無効化する | SPEC U-4。180° 回転で右端=1、左端=N になる |
| クリック | `PageClickView`（NSViewRepresentable）で単クリックとダブルクリックのジェスチャを分ける。単クリックはダブルクリックの失敗を待って実行し、ダブルクリックは何もしない | SPEC §4.2.4。ダブルクリックを誤ってページ送りにしない |
| キーボード | メインウインドウに `NSEvent` のローカルモニタを付け、シート・パネル表示中は無効化する。←→↑↓だけを処理する | SPEC §4.2.5。フォーカスに依存せず、追加キーは実装しない |
| 設定キー | `recentFiles: [String]`、`pagePositions: [String: Int]`、`windowFrame: [String: Double]`。詳細は 2.4 | SPEC §6.1 |
| 保存タイミング | 最近ファイルはオープン成功時。ページ位置は 0.5 秒デバウンス＋切替・終了時。ウインドウ枠は 0.3 秒デバウンス＋終了時 | SPEC §6.2。クラッシュ時の復元と書き込み回数の両立 |
| 履歴の後始末 | 21 件目で最古を削除し、そのページ位置も削除。Delete All は履歴と全ページ位置を削除。存在しないパスは選択時に通知して削除 | SPEC §6.2 / §7 #10 / #11 |
| ローカライズ | `Localizable.xcstrings`（String Catalog）。開発言語は en、日本語を追加する。Core はエラー型、UI でローカライズする | SPEC §4.4 / §5。Xcode 標準で管理し、翻訳漏れをレビューしやすくする |
| アイコン | 旧リポジトリの `icon/ComicsViewer.iconset/` の PNG を `Assets.xcassets/AppIcon.appiconset` にコピーし、`Contents.json` を作る。`.ico` は使わない | SPEC §5 / §8。既存の図案を流用する。旧リポジトリは読み取りのみ |
| テスト | Swift Testing。純ロジック、アーカイブの合成フィクスチャ、設定、JPEG のデコードを自動化する。GIF / WebP / TIFF / VoiceOver / TCC は手動 | SPEC §5 / §7 #23。自動テストの画像は jpg のみでよい |
| 計測 | `ComicsViewer2Bench` で M1-2 のスパイクと M1-6 の性能・メモリを測る。結果は `docs/MEASURE-M1.md` | 再現可能な計測。GUI の体感はユーザー確認待ち |
| ログ | `os.Logger` の subsystem は Bundle Identifier。フルパスは出さず、必要ならファイル名・エントリ名だけにする | SPEC §4.4 / §5 プライバシー |
| エラー | Core は型付きエラー（開けない・画像なし・エントリ読み込み失敗・上限超過など）。オープン失敗はシート、ページ失敗はステータス行 | SPEC §4.4。直前のアーカイブは成功時だけ差し替える |
| 文字コード / 並び | エントリ名は UTF-8 フラグ優先、CP932、UTF-8 の順でデコードする。並びは UTF-16 コード単位の辞書順（大文字小文字を区別） | SPEC §4.3.2 / §4.3.3。旧実装の `QStringList::sort()` と同じ順序 |
| ウインドウ復元 | `windowFrame` をカスタム保存し、可視領域と交差しない場合は最寄りの可視領域に補正する。`NSWindow.isRestorable = false` で OS の二重复元を避ける | SPEC §4.2.1 / §6.2 |

### 2.3 画面構成と状態の流れ

```text
ComicsViewer2App
└─ Window("ComicsViewer2")
   └─ ViewerRootView
      ├─ PageCanvasView
      │  ├─ Image（単独ページまたは見開き合成）
      │  ├─ 読み込み中の表示（1 秒経過後）
      │  └─ PageClickView（NSViewRepresentable）
      ├─ PageSliderView（180° 回転 Slider + ページ番号）
      └─ StatusBarView（ページエラーがあるときだけ）
```

- `ViewerModel` は `@MainActor` の `ObservableObject`。現在ページ、ページセット、表示画像、読み込み中、エラー、最近ファイルを持つ。
- `ArchiveSession` は actor。ZIPFoundation の `Archive` とネストのキャッシュを所有し、スキャンとページデータの抽出を直列化する。
- `ImagePipeline` は actor。ページデータのデコードとダウンサンプルを行い、UI には不変の `CGImage` ラッパーを返す。
- `WindowAccessor` が `NSWindow` を取得し、タイトル更新、フレーム復元、保存通知の購読を行う。
- `WindowKeyMonitor` が矢印キーを処理する。`AppCommands` が File / About / Quit のメニューを構成する。
- `NSOpenPanel` は単一選択、`.zip` / `.cbz` を既定フィルタ、すべてのファイルも選択可能にする。

モジュール構成：

| ディレクトリ | 役割 |
| --- | --- |
| `ComicsViewer2/App` | App エントリ、メニュー、ウインドウ、キー、ファイル選択、終了処理 |
| `ComicsViewer2/Views` | ルート、ページ、スライダー、ステータス |
| `ComicsViewer2/ViewModels` | `ViewerModel`（UI 状態とユースケースの調整） |
| `ComicsViewer2/Core/Model` | `ComicBook`、`PageInfo`、`PageSet` |
| `ComicsViewer2/Core/Archive` | スキャン、エントリ名、分類、部分読み取り、ネストキャッシュ、エラー |
| `ComicsViewer2/Core/Imaging` | ImageIO デコード、見開き合成、画像キャッシュ、寸法プローブ |
| `ComicsViewer2/Core/Navigation` | ページ・ページセット移動の純関数 |
| `ComicsViewer2/Core/Settings` | 最近ファイル、ページ位置、ウインドウ枠 |
| `ComicsViewer2/Core/Support` | `AppInfo`、上限値、ログ |
| `ComicsViewer2/Resources` | `Assets.xcassets`、`Localizable.xcstrings` |
| `ComicsViewer2Tests` | Swift Testing の単体・統合テスト、フィクスチャ生成 |
| `Tools` | `archive-benchmark.swift`（スパイク・計測用） |

### 2.4 設定の保存キー

保存先は `UserDefaults`（`~/Library/Preferences/net.wizard-limit.comicsviewer2.plist`）。App Sandbox は無効。

| キー | 型 | 内容 |
| --- | --- | --- |
| `recentFiles` | `[String]` | 標準化した絶対パス。新しい順、最大 20 件。重複は先頭へ移動 |
| `pagePositions` | `[String: Int]` | 標準化した絶対パス → 1 始まりのページ番号。現在ページ（見開きなら右ページ） |
| `windowFrame` | `[String: Double]` | `x`、`y`、`width`、`height`。Cocoa のスクリーン座標 |

- 最近ファイルの追加・削除、ページ位置の保存・削除は `SettingsStore` に集約する。
- ページ位置は、そのアーカイブが最近一覧に含まれている場合だけ保存する。
- 21 件目で押し出されたパス、Delete All、存在しないパスは、対応するページ位置も削除する。
- ウインドウ枠は保存時に可視領域と交差するか確認し、交差しなければ最寄りの可視領域へ補正する。
- 旧 Qt 版 QSettings からの移行は行わない。

### 2.5 アーカイブと画像の処理方針

1. `ArchiveSession.open(url:)` が ZIPFoundation でトップレベルを開き、再帰スキャンして `ComicBook` を返す。
2. スキャンは各階層で全エントリ（サブディレクトリ含む）を取得し、UTF-16 コード単位の辞書順に並べる。
3. `.zip` はサブ zip としてその位置で深さ優先展開する。深さ上限は 4。`.cbz` は展開しない。壊れたサブ zip はログに残して読み飛ばす。
4. ページ候補は UTType が画像に準拠するもの、または拡張子なし・未知拡張子で先頭 256 KiB の sniff が通るもの。ディレクトリは除外する。
5. ページデータの読み込みは、ネストのチェーンをたどって `Data` を取得する。展開後のサイズは 512 MiB、画素数は 2 億を上限とし、超過はページエラーにする。
6. ページの寸法は必要になった時点で `PageMetricsStore` がヘッダから取得する。表示デコードも同じ寸法を共有する。
7. 表示デコードは `CGImageSourceCreateThumbnailAtIndex` に `kCGImageSourceCreateThumbnailFromImageAlways`、`kCGImageSourceThumbnailMaxPixelSize`、`kCGImageSourceCreateThumbnailWithTransform` を指定する。アニメーションは index 0 のみ。
8. 見開きは 2 枚の `CGImage` を高さの最大値・幅の和の `CGContext` に上端揃えで描き、余白をページ背景色で塗って 1 枚にする。
9. オープンは新しい `ArchiveSession` のスキャンが成功してから現在のセッションと差し替える。失敗時は直前のセッション・表示・ページ位置を維持する。
10. ページ位置は成功したオープン後に復元し、範囲外なら 1 ページ目に補正する。

## 3. やらないこと（非目標）

- SPEC §2.2 の非スコープ（ズーム / パン / 回転、見開き手動切替、D&D、フルスクリーン専用操作、ファイル関連付け、左開き、自然順、アニメーション再生、配布・署名・公証、Windows / iOS など）。
- ZIP の作成・編集、ディスクへの展開、画像の書き出し。
- UI テスト、自動 GUI テスト。
- App Sandbox、security-scoped bookmark、署名・公証、公証用の設定。
- 旧 Qt 版の設定移行。
- M1 の範囲外の最適化（先読み範囲の拡大、ページ画像の永続キャッシュ、サムネイル一覧など）。
- Documents / Desktop / Downloads の TCC を回避する仕組み。OS の確認ダイアログは受け入れる。

## 4. 段階一覧

各段階は「ビルドとテストが通る」「その段階の成果物だけをコミットする」を完了条件に含める。前の段階の動作を壊した場合は、その段階で直す。

### M1-1：プロジェクト骨格

目的：xcodegen で app / test の骨格を作り、空のウインドウが起動するところまでを確認する。

成果物：

- `main` から `m1` ブランチを作成する。
- `project.yml`、`.gitignore` の更新（`*.xcodeproj`、`.build/`、`DerivedData/`、`*.xcresult`）。
- `ComicsViewer2App`、`AppInfo`、`ViewerRootView` のプレースホルダ。
- `ComicsViewer2Tests` と Swift Testing のスモークテスト（`AppInfo` の表示名・Bundle ID など）。
- `Assets.xcassets` と `AppIcon.appiconset`。旧リポジトリの `icon/ComicsViewer.iconset/` の PNG をコピーし、`Contents.json` を作る。アイコンの利用は旧リポジトリの LICENSE に従う。
- `Localizable.xcstrings` の器（中身は M1-6 で埋める）。
- `AGENTS.md` のビルド手順に `xcodegen generate` の前提を 1 行追記（承認済み）。
- `ComicsViewer2.xcodeproj` は生成物としてコミットしない。

完了条件：

- `xcodegen generate` が成功する。
- `xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 build` が成功する。
- `xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 test` が成功する。
- 空のウインドウが 640 × 480 で起動し、タイトルが `ComicsViewer2`、Dock / Finder にアイコンが出る。
- Bundle Identifier が `net.wizard-limit.comicsviewer2`、テストが `net.wizard-limit.comicsviewer2.tests` である。
- `M1-1: プロジェクト骨格とビルド確認` でコミットしている。

### M1-2：ZIPFoundation スパイク

目的：SPEC §9.1 U-2 の (a)〜(d) を実測し、M1-3 に進めるか判断する。**ブロッカーが出たらこの段階で止めて報告し、代替を相談する。**

成果物：

- `project.yml` に ZIPFoundation の SPM 依存（`exactVersion: 0.9.20`）を追加する。
- `ComicsViewer2Bench` ターゲットと `Tools/archive-benchmark.swift` を追加する。
- `docs/MEASURE-M1.md` を新規作成し、環境・コマンド・結果・未確認を記録する。
- スパイク項目：
  - (a) CP932（Shift-JIS）名と UTF-8 フラグ付き名が正しく取得できる。`pathEncoding` と `path(using:)` の実際の挙動を記録する。
  - (b) ネスト zip をメモリ上（`Archive(data:)` 等）で開き、エントリ一覧とページデータを取り出せる。
  - (c) ZIP64 メタデータと大量エントリ（約 70,000 件）を開いて一覧できる。4 GiB 超の実体作成は必要になった時点で行う（M1-2 では必須にしない）。
  - (d) 200 MB / 100 ページのアーカイブを開き、ページ一覧を構築する時間を測る。1 ページ目のデータ取得も測る。
  - 追加確認：壊れた zip、CRC エラー、暗号化エントリ、非対応圧縮の失敗の型。ヘッダ用の先頭部分展開が可能か。
- ZIP64 メタデータと 70,000 エントリの検証は一時領域で行い、計測後は削除する。4 GiB 超の実体作成は必要になった時点で行う。容量・時間が足りない場合は、勝手に未確認にせずユーザーへ相談する。
- CP932 名の書き込みが ZIPFoundation でできない場合は、テスト用の最小 ZIP フィクスチャ作成方法（保存エントリのみ）を検討し、MEASURE に記録する。

完了条件：

- `ComicsViewer2` のビルドとテスト、`ComicsViewer2Bench` のビルドが成功する。
- (a)〜(d) のすべてに結果（成功 / 失敗、時間、サイズ）がある。
- ブロッカーがない、またはブロッカーを報告して停止している。
- `M1-2: ZIPFoundation スパイクと計測` でコミットしている。

### M1-3：アーカイブ読み込みとページモデル

目的：UI を持たないコアのアーカイブ読み込みを完成させ、純ロジックのテストで固める。

成果物：

- `Core/Model`：`ComicBook`、`PageInfo`、`PageSource`、`PageSet`。
- `Core/Archive`：
  - `ArchiveSession`（actor、トップレベル `Archive`、ネストのチェーン解決）
  - `ArchiveScanner`（全エントリ、辞書順、深さ優先、深さ 4、`.cbz` 非再帰）
  - `EntryNameDecoder`（UTF-8 フラグ / CP932 / UTF-8）
  - `EntryPathComparator`（UTF-16 コード単位、大文字小文字区別）
  - `PageClassifier`（UTType / 先頭 256 KiB の sniff、ディレクトリ除外）
  - `EntryPrefixReader`、`BoundedExtractor`、`Limits`（512 MiB / 2 億画素 / 深さ 4）
  - `NestedArchiveCache`（LRU 2 件 / 64 MiB）
  - `ArchiveError`（開けない、画像なし、エントリ失敗、デコード失敗、上限超過、ネスト過深など）
- `Core/Navigation`：`PageNavigation`（1 始まりの公開値、次ページ、前ページ、次セット、前セット、範囲外補正）。寸法は `PageMetrics` を注入して純粋に判定する。
- `Core/Imaging/PageMetricsStore`：必要なページの寸法を遅延取得してキャッシュする。ヘッダは先頭 256 KiB、取れない形式だけ上限内で全体を読む。
- テスト：並び順、サブディレクトリ、ネスト挿入、深さ 4、`.cbz` 非再帰、CP932 / UTF-8、未知拡張子の sniff、ディレクトリ除外、画像なし、壊れたネスト、上限、ページ番号、`PageNavigation` の全分岐。
- フィクスチャ：`ZipFixtureBuilder`（ZIPFoundation で生成）、`ImageFixtureBuilder`（ImageIO で JPEG を生成）。ネスト zip は内側を `Data` で作って外側に格納する。CP932 名はスパイク結果に応じて固定フィクスチャを使う。
- `ComicsViewer2Bench` にアーカイブを開いてページ一覧を出すモードを追加する。

完了条件：

- ビルドとテストが通る。新しいテストが主要分岐を覆っている。
- ベンチで合成アーカイブを開き、ページ数・順序・ネスト・深さ上限・エラーを確認できる。
- ページデータの読み込みは上限を超えた時点で中断し、クラッシュしない。
- `M1-3: アーカイブ読み込みとページモデル` でコミットしている。

### M1-4：表示とナビゲーション

目的：ページ画像を表示し、見開き・スライダー・クリック・キー・タイトルを仕様どおり動かす。

成果物：

- `ViewerModel`（`@MainActor`）：オープン、現在ページ、ページセット、画像、読み込み中、ページエラー、最近ファイルの更新通知。
- ページセット移動は、対象ページの寸法が必要なら `PageMetricsStore` の取得を非同期で待ってから移動する。連打時は最新の要求を優先し、古いオープン／デコード結果は世代番号で破棄する。
- `ImagePipeline`（actor）：エントリデータのデコード、表示サイズへのダウンサンプル、EXIF Orientation、アニメーション 1 コマ目、メモリ上限チェック。
- `SpreadComposer`：左右 2 枚を上端揃え・背景塗りで 1 枚に合成する。
- `PageImageCache`：現在ページセットと次のページ、最大 3 枚 / 128 MiB。表示サイズのバケット変更で再デコードする。
- `PageCanvasView`、`PageClickView`、`PageSliderView`、`StatusBarView`。
- `PageClickView` は単クリックとダブルクリックのジェスチャを分け、単クリックはダブルクリックの失敗を待って左右判定を実行する。ダブルクリックは何もしない。
- `WindowAccessor` で `NSWindow` のタイトルを `ComicsViewer2 - <絶対パス><ページ内パス>` に更新する。
- `WindowKeyMonitor` で ← → ↑ ↓ を処理する。シート / ファイルパネル表示中は無効。
- 1 秒以上かかる読み込みの進行表示、ページエラーのステータス表示、オープン失敗時のシート。
- テスト：見開き判定、移動、端の停止、スライダー値のマッピング、JPEG のダウンサンプル寸法、EXIF Orientation、見開き合成の寸法、オープン失敗時に前のアーカイブが残ること（偽セッションで確認）。
- 手動確認：クリック左右、ダブルクリック無視、矢印キー、スライダーの向き、ページ番号、タイトル、Retina の見え方。

完了条件：

- ビルドとテストが通る。
- 合成アーカイブで 1 ページ目が表示され、見開き・単独・最終ページが仕様どおりになる。
- 未オープン時はスライダーが無効で「— / —」になる。
- `M1-4: ページ表示とナビゲーション` でコミットしている。

### M1-5：設定と履歴

目的：最近ファイル、ページ位置、ウインドウ枠、メニューを完成させる。

成果物：

- `SettingsStore`、`SettingsKeys`、`RecentFilesStore`、`WindowFrameStore`。
- 最近ファイル：成功時に標準化した絶対パスを先頭へ追加。20 件上限、重複移動、押し出し時のページ位置削除。
- ページ位置：0.5 秒デバウンス、アーカイブ切替時・終了時に確定。最近一覧にある場合だけ保存。範囲外は 1 ページ目。
- Delete All：履歴と全ページ位置を削除（確認なし）。現在のアーカイブも一覧から外し、終了時にもページ位置を保存しない。
- 存在しない最近ファイル：通知して履歴とページ位置から削除。現在の表示は維持。
- `AppCommands`：File > Open…（Cmd+O）、Open Recent（絶対パス、最大 20、空なら無効）、Delete All、About ComicsViewer2、Quit ComicsViewer2。
- `NSOpenPanel`：単一選択、zip / cbz 既定フィルタ、すべてのファイル可、読み取り専用。
- `NSWindow` の frame 復元・保存、可視領域クランプ、フルスクリーン中は保存しない、`isRestorable = false`。
- `AppDelegate`（または同等）で終了時にページ位置とウインドウ枠を flush する。
- テスト：`UserDefaults(suiteName:)` を使った最近 20 件、重複、削除、ページ位置、範囲外、ウインドウ枠クランプ、存在しないパス。
- 手動確認：21 件、Delete All、再起動後の復元、画面外の補正、メニューの絶対パス表示。

完了条件：

- ビルドとテストが通る。
- 再起動後にページ位置とウインドウ枠が復元される。
- 21 件目で最古が消え、対応するページ位置も消える。
- `M1-5: 設定・履歴・ウインドウ復元` でコミットしている。

### M1-6：仕上げと受け入れ確認

目的：SPEC §7 の #1〜#23 を確認し、M1 の実測と未確認項目を残す。M1-6 では新しい機能を追加せず、仕上げと確認だけを行う。

成果物：

- `Localizable.xcstrings` の日本語 / 英語を完成させる。メニュー、エラー、アクセシビリティラベルを含める。
- VoiceOver ラベル（ページ画像、スライダー、ページ番号）とキーボードだけでの操作確認。
- オープン失敗のシート、ページ失敗のステータス、エラー解除の確認。
- アイコン、ライト / ダーク、Retina、TCC の確認。
- `docs/MEASURE-M1.md` を完成させる：
  - 環境（macOS / Xcode / Swift / ZIPFoundation / xcodegen、arm64）
  - 起動時間、200 MB / 100 ページのオープン、ページ移動 p95
  - 6000 × 9000 JPEG の常駐・ピークメモリ
  - 破損 10 種、開閉 100 回
  - 受け入れ #1〜#23 の結果（自動 / 手動 / ユーザー確認待ち）
  - 未確認項目と理由
- Universal 2 ビルドを確認する。arm64 で実行確認し、x86_64 の実行は Rosetta の有無に応じてユーザー確認待ちにする。
- `AGENTS.md` のビルド / テストコマンドを最終確定する（`xcodegen generate` の前提を含む。承認済み）。
- 性能・メモリの数値は実測だけを書き、目標値と区別する。

完了条件：

- ユニットテストがすべて通る。
- 受け入れ #1〜#23 を確認し、未確認は「ユーザー確認待ち」と明記している。
- `docs/MEASURE-M1.md` が完成している。
- `M1-6: M1 の受け入れ確認と計測` でコミットしている。

## 5. テスト方針

### 5.1 自動テスト（`ComicsViewer2Tests`、Swift Testing）

| 対象 | テスト内容 |
| --- | --- |
| `EntryNameDecoder` | UTF-8 フラグ、CP932、UTF-8 フォールバック、壊れた名前、ASCII |
| `EntryPathComparator` | UTF-16 コード単位、大文字小文字の区別、`page10` < `page2` の辞書順、日本語名 |
| `ArchiveScanner` | サブディレクトリ、辞書順、ネストの深さ優先挿入、深さ 4、`.cbz` 非再帰、ディレクトリ除外、`.zip` 優先 |
| `PageClassifier` | jpg / jpeg / png、拡張子なしの sniff、未知拡張子、既知の非画像拡張子、壊れた画像 |
| `Limits` / `BoundedExtractor` | 512 MiB、2 億画素、ネスト過深、展開中の中断（テスト用に小さい上限を注入） |
| `PageNavigation` | 1 ページ目、2 ページ目、最終ページ、縦長 2 枚、横長、正方形、重なり得る見開き、端の停止 |
| エラー | 壊れた zip、ZIP でない、画像なし、壊れたネスト、エントリ読み込み失敗、デコード失敗 |
| `ImagePipeline` | JPEG のダウンサンプル、EXIF Orientation、アニメーションの index 0（jpg のみ自動） |
| `SpreadComposer` | 高さの最大、幅の和、上端揃え、背景色、左右の順序 |
| `SettingsStore` | 最近 20 件、重複移動、押し出し、ページ位置、Delete All、範囲外、存在しないパス |
| `WindowFrameStore` | 保存・復元、画面外のクランプ、フルスクリーン時の保存抑止 |
| `ViewerModel` | オープン成功 / 失敗、前の表示維持、ページ復元、範囲外補正（偽 `ArchiveSession` を注入） |

### 5.2 フィクスチャ

- テスト用 zip はテスト実行時に一時ディレクトリへ生成し、終了時に削除する。実在の個人パスを使わない。
- `ZipFixtureBuilder` は ZIPFoundation で通常の zip、ネスト zip、大量エントリを作る。
- CP932 名を ZIPFoundation で書き込めない場合は、保存エントリのみの最小 ZIP ライタをテスト側に用意する（アプリ本体は ZIPFoundation のまま）。
- 画像は `ImageIO` の `CGImageDestination` で縦長・横長・正方形の JPEG を生成する。GIF / WebP / TIFF は手動確認用のサンプルを別に用意する。
- ZIP64 メタデータ / 70,000 エントリは M1-2 のベンチで検証し、通常のユニットテストには含めない（実行時間を抑える）。4 GiB 超の実体作成は必要になった時点で行う。
- 壊れたサンプルは、切り詰め、中央ディレクトリ破壊、ランダムバイト、空 zip、画像なし、壊れたネストなど 10 種をテストで生成する。

### 5.3 手動確認

GUI の体感、見開きの見え方、クリック左右、ダブルクリック無視、スライダーの向き、タイトル、Retina、ライト / ダーク、TCC の確認ダイアログ、VoiceOver、システム言語の切替、アイコンは手動確認とする。確認できない項目は `docs/MEASURE-M1.md` に「ユーザー確認待ち」と書く。

### 5.4 計測

- `ComicsViewer2Bench` に次のモードを用意する（M1-2 でスパイク、M1-3 以降でコアを共有）。
  - `--spike`：M1-2 の (a)〜(d)
  - `--open <path>`：オープンとページ一覧構築
  - `--decode <path>`：ページデータの取得とデコード
  - `--open-close <path> --count 100`：開閉の繰り返しとメモリ
- 計測はウォームアップ 1 回＋5 回、中央値と p95 を記録する。時間は `ContinuousClock`、メモリは `task_vm_info` の resident size を使う。
- アプリ側に `OSSignposter` を置き、`archive.open`、`page.decode`、`page.display`、`app.launch` の区間を Instruments で確認できるようにする。
- 目標は SPEC §5 の値。実測と目標を混ぜず、`docs/MEASURE-M1.md` に環境・フィクスチャ規模・コマンド・結果を書く。

### 5.5 実行コマンド

```sh
xcodegen generate
xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
  -configuration Debug -derivedDataPath .build build
xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
  -destination 'platform=macOS' -derivedDataPath .build test
xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2Bench \
  -configuration Release -derivedDataPath .build build

# Universal 2 のビルド確認（M1-6）
xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
  -configuration Release -derivedDataPath .build \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build
```

M1-1 で `AGENTS.md` のコマンドを実際に実行し、`-destination` や `-derivedDataPath` が必要なら確定版に更新する。`xcodegen generate` の前提は AGENTS に追記する（承認済み）。

## 6. リスクと未決事項

| 種別 | 内容 | 影響 | 対応・確認先 |
| --- | --- | --- | --- |
| リスク | CP932 名の扱い。ZIPFoundation の `pathEncoding` が UTF-8 フラグと CP932 を仕様どおりに切り替えられない可能性 | ページ名が文字化けする、ページが一覧に入らない | M1-2 の (a) で実測。ブロッカーなら停止して代替（raw 名の読み取り、別ライブラリ）を相談 |
| リスク | ZIP64 メタデータ / 70,000 エントリの検証に時間・ディスクを使う | M1-2 が進まない | 一時領域で作成し、計測後に削除。4 GiB 超の実体作成は必要になった時点で行う。困難なら停止して相談 |
| リスク | 200 MB / 100 ページのオープン 2 秒、ページ移動 150 ms を満たせない | 受け入れ #18 未達 | M1-2 でアーカイブ、M1-6 でアプリ全体を計測。ヘッダ読み取りとネスト展開を調整 |
| リスク | ページ寸法の遅延取得が、見開き移動のたびに遅い | ページセット送りの体感が悪化 | ヘッダは 256 KiB で打ち切り、寸法をキャッシュ。M1-4 で p95 を測る |
| リスク | xcodegen が開発環境の追加ツールになる。生成物をコミットしないため、fresh clone で `xcodegen generate` が必要 | ビルド手順の迷い | M1-1 で `AGENTS.md` に追記。xcodegen 2.46.0 を前提に明記 |
| リスク | 旧 iconset の PNG を Asset Catalog に移すとき、サイズ・命名・`Contents.json` を間違える | アイコンが表示されない | M1-1 で 16〜512 の 1x/2x を確認し、ビルド後のアイコンを手動確認 |
| リスク | 日本語 / 英語の翻訳漏れ、String Catalog のキー重複 | 一部 UI が英語のまま | M1-6 で全文字列をレビュー。開発言語 en、ja を追加 |
| リスク | 画像キャッシュ（128 MiB）とネストキャッシュ（64 MiB）の合計がメモリ目標を圧迫する | 受け入れ #18 未達 | M1-4 / M1-6 で計測し、上限や保持枚数を下げる。通常の単一 zip ではネストキャッシュを使わない |
| リスク | SwiftUI Slider の 180° 回転でドラッグ方向やアクセシビリティが想定と違う | 受け入れ #8 未達 | M1-4 で手動確認。必要なら `NSSlider` の value マッピングに切り替える |
| リスク | Swift 6 の strict concurrency と ZIPFoundation の非 Sendable な型 | コンパイルエラー、データ競合 | `ArchiveSession` / `ImagePipeline` を actor に閉じ込め、UI には Sendable な値だけ渡す |
| リスク | ZIP64 / 70,000 エントリのベンチが通常のテストを遅くする | 開発サイクルの悪化 | ベンチ専用モードにし、通常の `xcodebuild test` には含めない |
| リスク | Universal 2 の x86_64 実行を Rosetta なしで確認できない | 受け入れ #1 の実行確認が未完了 | ビルドは確認し、実行はユーザー確認待ちとして記録 |
| リスク | TCC の確認ダイアログや VoiceOver の読み上げは自動化できない | TCC の確認と受け入れ #20 が未確認 | M1-6 で手動確認し、MEASURE に「ユーザー確認待ち」と記録 |

### 6.1 解決済みの決定事項（2026-11-19 承認）

- `.xcodeproj` はコミットせず、`project.yml` のみを正とする（xcodegen 2.46.0 前提）。
- `ComicsViewer2Bench` を M1 の成果物に含める。
- `AGENTS.md` に `xcodegen generate` の前提を追記する。
- 開発言語は en とし、日本語（ja）を追加する。
- `Package.resolved` は追跡せず、`project.yml` の `exactVersion` を固定点とする（SPEC v0.4）。

未決事項なし。

## 7. 変更履歴

| 日付 | 版 | 変更 | 理由 |
| --- | --- | --- | --- |
| 2026-11-19 | v0.1 | 初版。SPEC v0.3 に基づく M1 の段階・決定・テスト・リスクを策定 | M1 の実装開始前に、生成方法と検証順序を確定するため |
| 2026-11-19 | v0.2 | 承認済み。M1-2 の 4 GiB 超の実体作成を必要時まで延期し、ZIP64 メタデータと 70,000 エントリの検証に変更。xcodegen / bench / AGENTS 追記 / 開発言語 en の未決を解決済みに更新 | 承認内容をプランに反映し、M1-1 を開始できる状態にするため |
| 2026-11-19 | v0.3 | M1-6 完了。受け入れ #1〜#23 の確認結果と実測値を `docs/MEASURE-M1.md` に記録。VoiceOver の実読み上げのみユーザー確認待ち | M1 の受け入れ確認を完了し、未確認事項を明示するため |
