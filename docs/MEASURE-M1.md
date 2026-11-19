# M1 実測メモ

- 計測日：2026-11-19
- 対象：M1-2「ZIPFoundation スパイク」および M1-6「受け入れ確認と計測」（SPEC v0.7 §7、§5、§9.1 U-2）
- 状態：M1-6 完了（VoiceOver の実読み上げのみユーザー確認待ち）
- 環境：macOS 27.2.1（Build 26B131）/ Xcode 27.2（27B52）/ Swift 6.4.2（Swift 6 言語モード）/ arm64（Apple Silicon、32 GB）/ xcodegen 2.46.0 / Retina 2880 × 1864（表示スケール 2）
- 依存：ZIPFoundation 0.9.20（revision `22787ffb59de99e5dc1fbfe80b19c97a904ad48d`、`project.yml` の `exactVersion` で固定）
- フィクスチャ：`/tmp` 配下に生成し、計測後に削除した。個人パス・ホスト名は含めない

## 実行コマンド

```sh
xcodegen generate

xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2Bench \
  -configuration Release -derivedDataPath .build build

.build/Build/Products/Release/ComicsViewer2Bench --spike

xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
  -configuration Debug -derivedDataPath .build build

xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
  -destination 'platform=macOS' -derivedDataPath .build test
```

結果：

- `ComicsViewer2Bench` のビルド：成功
- `ComicsViewer2` のビルド：成功
- `ComicsViewer2` のテスト：成功（Swift Testing 3 件、既存の `AppInfoTests`）
- `--spike`：完了（下記 (a)〜(e)）

## フィクスチャ

| 用途 | 作り方 | 規模 |
| --- | --- | --- |
| CP932 名 | 保存エントリのみの最小 ZIP ライタで、ファイル名を Shift-JIS バイト列にして作成 | 1 エントリ、名前 11 バイト、フラグ 0 |
| UTF-8 名 | ZIPFoundation で作成 | 1 エントリ |
| ネスト | ZIPFoundation で内側から外側へ 4 段作成し、読み取りは `Archive(data:)` でメモリ上 | 深さ 4、最終ページ JPEG 7 KiB |
| 小さな ZIP64 | 最小 ZIP ライタで EOCD64・ロケータ・ZIP64 extra field を付与 | 1 エントリ、237 バイト |
| 大量エントリ | 最小 ZIP ライタで空エントリを 70,000 件、ZIP64 EOCD | 7.4 MB |
| 性能用 | 2.1 MB の JPEG 1 枚を 100 ページ分、deflate で格納 | 211.4 MB、100 ページ、1400 × 1900 |

- CP932 名の作成に ZIPFoundation は使えないため、テスト用の最小 ZIP ライタを使った。アプリ本体は ZIPFoundation のままとする。
- 70,000 エントリも最小 ZIP ライタで作成し、ZIPFoundation の読み取りを検証した。
- 4 GiB 超の実体は作成していない（承認済みの延期）。

## (a) エントリ名の文字コード

| 項目 | 実測結果 |
| --- | --- |
| CP932 フィクスチャの local header flag | 0（UTF-8 ビットなし） |
| CP932 の `entry.path` | `"âyü[âW1.jpg"`（Code Page 437 相当の文字化け） |
| CP932 の `entry.path(using: .shiftJIS)` | `"ページ1.jpg"`（正しい） |
| CP932 の `entry.path(using: .utf8)` | 空文字 |
| `Archive(pathEncoding: .shiftJIS)` の subscript | 見つかる |
| 上記 subscript の抽出 | 成功（元データと一致） |
| UTF-8 フィクスチャの local header flag | 2048（UTF-8 ビットあり） |
| UTF-8 の `entry.path` / `path(using: .utf8)` | `"ページ1.jpg"`（正しい） |
| UTF-8 の `path(using: .shiftJIS)` | 空文字 |
| ZIPFoundation で `pathEncoding: .shiftJIS` を指定して書き込み | local header flag は 2048 のまま。CP932 バイト列では書かれない |

判断：

- 読み取りは、`entry.path(using: .utf8)` が非空なら UTF-8、空なら `entry.path(using: .shiftJIS)` を使う方式が、今回の CP932 / UTF-8 サンプルで成立した。
- ZIPFoundation の公開 API には「UTF-8 ビットが立っているか」を直接返すものがない。上記はフラグを直接見るのではなく、UTF-8 デコードの成否で代替している。CP932 のバイト列がたまたま UTF-8 として妥当になる名前では誤判定の可能性が残る（M1-3 のリスク）。
- ZIPFoundation の書き込みは常に UTF-8（bit 11）で、`pathEncoding` を指定しても CP932 では書けない。CP932 名のテストフィクスチャには最小 ZIP ライタが必要。

## (b) ネスト zip

| 項目 | 実測結果 |
| --- | --- |
| `Archive(data:)` で開く | 成功 |
| 到達した深さ | 4 |
| 発見したページ | `nested-level2.zip/nested-level3.zip/nested-level4.zip/page.jpg` |
| 最深部のページデータ | 元の JPEG と一致 |
| 各階層のサイズ | 7〜8 KiB |

判断：メモリ上のネスト zip の再帰展開は問題ない。深さ 4 の実装に進める。

## (c) ZIP64 と大量エントリ

### 小さな ZIP64 サンプル

| 項目 | 実測結果 |
| --- | --- |
| EOCD64 | あり |
| ZIP64 EOCD ロケータ | あり |
| ZIP64 extra field | あり |
| ZIPFoundation で開く | 成功 |
| エントリ | `zip64.txt`、uncompressedSize 5 |
| 抽出 | 成功（元データと一致） |
| サイズ | 237 バイト |

判断：EOCD64・ロケータ・ZIP64 extra field の読み取りは動作する。

### 70,000 エントリ

| 項目 | 実測結果 |
| --- | --- |
| エントリ数 | 70,000 |
| アーカイブサイズ | 7.4 MB |
| フィクスチャ作成時間 | 24.383 ms（最小 ZIP ライタ） |
| オープン＋一覧（ウォームアップ 1 回＋5 回） | median 203.535 ms / p95 253.815 ms / min 197.626 ms / max 253.815 ms |
| 常駐メモリ増分 | 82 KB |
| EOCD64 | あり |
| ZIP64 EOCD ロケータ | あり |
| ZIP64 extra field | なし（エントリサイズが 4 GiB 未満のため） |

判断：70,000 エントリの ZIP64 アーカイブを ZIPFoundation で一覧できる。per-entry の ZIP64 extra field は、別途作成した小さな ZIP64 サンプルで確認した。

### 4 GiB 超

- 実体は作成していない。ユーザー承認により、必要になった時点で行う。
- **未確認**：4 GiB を超えるエントリの実データ読み取り。

## (d) 性能（200 MB / 100 ページ相当）

フィクスチャ：2.1 MB の JPEG（1400 × 1900）を 100 枚、deflate で格納。総サイズ 211.4 MB。

| 項目 | 実測結果 |
| --- | --- |
| アーカイブ作成 | 3,274.983 ms（deflate、参考値） |
| ページ数 | 100 |
| 一覧構築（ウォームアップ 1 回＋5 回） | median 0.278 ms / p95 0.289 ms / min 0.265 ms / max 0.289 ms |
| 1 ページ目のデータ取得（5 回） | median 7.028 ms / p95 7.382 ms / min 6.846 ms / max 7.382 ms |
| 1 ページ目のデコード（5 回） | median 15.460 ms / p95 16.415 ms / min 14.901 ms / max 16.415 ms |
| 抽出データ | 2.1 MB、元 JPEG と一致 |
| デコード元の寸法 | 1400 × 1900 |
| 常駐メモリ増分 | 一覧 16 KB / 抽出 1.8 MB / デコード 132.9 MB |

注意：

- 一覧・抽出・デコードはベンチプロセス内のコア処理の実測で、アプリ全体の起動・UI 表示は含まない。
- デコードの 132.9 MB は ImageIO・CGContext・キャッシュを含むベンチプロセスの増分で、SPEC §5 の「6000 × 9000 JPEG を表示したときの常駐 250 MB」とは条件が異なる。M1-6 でアプリ全体の条件を測る。
- 計測はウォームアップ 1 回＋5 回。ファイルは OS のページキャッシュに載った状態の値。

SPEC §5 との比較：

| SPEC の目標 | 実測 | 判定 |
| --- | --- | --- |
| 200 MB / 100 ページの 1 ページ目まで 2 秒 | 一覧 0.289 ms p95、抽出 7.382 ms p95、デコード 16.415 ms p95（コアのみ） | 目標内。アプリ全体は M1-6 |
| ページ一覧の構築 3 秒 | 0.289 ms p95 | 目標内 |
| ページ移動 p95 150 ms | 抽出＋デコードの合計は約 23.8 ms（p95 の単純合計） | 目標内。UI 表示は M1-6 |
| 6000 × 9000 JPEG のメモリ | 今回の 2.1 MB / 1400 × 1900 では未計測 | **未確認**（M1-6） |

## (e) 失敗系と部分読み取り

| ケース | 実測結果 |
| --- | --- |
| 壊れた zip（先頭半分に切り詰め） | `ZIPFoundation.Archive.ArchiveError: missingEndOfCentralDirectoryRecord` |
| CRC エラー（データ 1 バイトを破壊） | 例外は出ない。`extract` の戻り CRC が `entry.checksum` と不一致（期待 `0x3610A686`、実測 `0xFC74610A`） |
| 暗号化エントリ（フラグ bit 0） | 例外は出ない。エントリが一覧から消え、`Archive` の列挙が 0 件になる。暗号化エントリの後ろの通常エントリも見えない |
| 非対応圧縮方式（method 12） | `ZIPFoundation.Archive.ArchiveError: invalidCompressionMethod` |
| 先頭部分の読み取り | `bufferSize` を上限にして consumer で打ち切る方式が動作。JPEG は 4 KiB で 1400 × 1900 の寸法が取れた。16 / 64 / 256 KiB でも同じ |

判断：

- CRC は ZIPFoundation が自動では照合しない。M1-3 で `extract` の戻り値と `entry.checksum` を比較する必要がある。
- 暗号化エントリは ZIPFoundation 0.9.20 がエラーにせず、一覧から除外する。暗号化エントリが先頭にあると、後続の通常エントリも列挙されない。M1-3 では次のどちらかを決める必要がある。
  - 暗号化を含むアーカイブ全体を「開けない」として扱う。
  - 中央ディレクトリを自前で読み、暗号化エントリを検出して個別に失敗扱いにする。
- 先頭 4 KiB で JPEG の寸法が取れるため、M1-3 のヘッダ取得は 256 KiB 上限で十分に余裕がある。ただし形式によって必要バイト数が違うため、失敗時は上限内で全体を読むフォールバックを維持する。

## M1-2 時点の未確認事項（M1-6 で更新）

- 4 GiB 超の実エントリ（承認済みの延期。M1-6 でも未実施）。
- 実際に暗号化された ZIP の挙動。M1-2 ではフラグだけを立てた合成エントリで確認した。M1-6 では `zip -P` の実暗号化 ZIP を開き、UI のシート表示まで確認した（下記）。
- アプリ全体の起動時間、UI のページ移動、6000 × 9000 JPEG のメモリ、Retina、TCC は M1-6 で実測・確認した（下記）。VoiceOver の実読み上げのみユーザー確認待ち。
- ZIPFoundation の書き込みで 70,000 エントリを作る時間（今回は読み取り検証用に最小 ZIP ライタで作成）。M1-6 でも未計測。
- `pathEncoding` を使わずに `entry.path` だけで CP932 を読む方法（文字化けするため採用しない）。

## ブロッカー判定

- CP932 名の読み取り：**ブロッカーなし**。`path(using: .shiftJIS)` と `pathEncoding: .shiftJIS` の subscript で動作する。
- ネスト zip：**ブロッカーなし**。メモリ上で深さ 4 まで動作する。
- 性能：**ブロッカーなし**。200 MB / 100 ページ相当の一覧・抽出・デコードは SPEC 目標に十分収まる。
- ZIP64：**ブロッカーなし**。EOCD64・ロケータ・extra field を読める。
- 暗号化エントリの扱い：**M1-3 の実装課題**。ZIPFoundation がエントリを列挙しないため、上記のどちらかの方針を決める必要がある。M1-2 の完了は妨げない。

---

# M1-6 受け入れ確認と計測

## 実行コマンド

```sh
xcodegen generate

xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
  -configuration Debug -derivedDataPath .build build

xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
  -destination 'platform=macOS' -derivedDataPath .build test

xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2Bench \
  -configuration Release -derivedDataPath .build build

# フィクスチャ生成（/tmp 配下。計測後に削除する）
.build/Build/Products/Release/ComicsViewer2Bench --fixtures /tmp/comicsviewer2-m1-6

# コアのオープンと 1 ページ目デコード
.build/Build/Products/Release/ComicsViewer2Bench \
  --open-timing /tmp/comicsviewer2-m1-6/acceptance-100pages.zip

# コアのページ移動（抽出＋デコード）
.build/Build/Products/Release/ComicsViewer2Bench \
  --page-turns /tmp/comicsviewer2-m1-6/acceptance-100pages.zip

# 6000 × 9000 JPEG のデコードメモリ
.build/Build/Products/Release/ComicsViewer2Bench \
  --memory /tmp/comicsviewer2-m1-6/large-6000x9000.jpg

# 開閉 100 回（1 イテレーションごとに autorelease pool を破棄）
.build/Build/Products/Release/ComicsViewer2Bench \
  --open-close-sync /tmp/comicsviewer2-m1-6/launch.cbz --count 100

# 破損 10 種
.build/Build/Products/Release/ComicsViewer2Bench --corrupt-samples

# Universal 2
xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
  -configuration Release -derivedDataPath .build \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build
```

結果：

- `ComicsViewer2` の Debug ビルド：成功
- `ComicsViewer2` のテスト：成功（77 件 / 14 スイート、既存の 77 件を含む）
- `ComicsViewer2Bench` の Release ビルド：成功
- Universal 2 の Release ビルド：成功。`lipo -archs` は `x86_64 arm64`
- x86_64 は Rosetta 2 上で起動し、`vmmap` で `X86-64 (translated)`、Open Recent からページ表示まで確認した

## M1-6 フィクスチャ

| 用途 | 作り方 | 規模 |
| --- | --- | --- |
| 起動・開閉用 | 4 ページの JPEG を deflate で格納 | `launch.cbz`、258 KiB、200 × 300 |
| 200 MB / 100 ページ | 2.1 MB の JPEG 1 枚を 100 ページ分、deflate で格納 | `acceptance-100pages.zip`、211.4 MB、100 ページ、1400 × 1900 |
| 大型画像 | 6000 × 9000 の JPEG を単一ページで格納 | `large-6000x9000.cbz`、13 KiB（JPEG は 1.3 MB） |
| 表示確認 | 縦長 3 枚、横長 1 枚、正方形 1 枚、最終ページ 1 枚 | `layout.zip`、6 ページ |
| 形式確認 | GIF / WebP / TIFF / アニメーション GIF / 未知拡張子 `.xyz` | `formats.zip`、5 ページ。`.bin` は既知の非画像拡張子として除外された |

- 大型画像は単色帯と縞模様で生成したため JPEG が 1.3 MB と小さい。メモリは画素数（6000 × 9000）に対するデコードで測った。
- フィクスチャはすべて `/tmp` 配下に生成し、計測後に削除した。

## 起動時間

アプリを終了し、1.5 秒待ってから `open -n` で起動し、AX で「ウインドウのタイトルがアーカイブを指し、ページ画像のアクセシビリティラベルが非空になるまで」をポーリングした。5 回の実測。

| 起動条件 | 各回（秒） | 中央値 | p95 |
| --- | --- | --- | --- |
| `launch.cbz`（4 ページ） | 0.602 / 0.315 / 0.325 / 0.340 / 0.373 | 0.340 s | 0.602 s |
| `acceptance-100pages.zip`（211.4 MB / 100 ページ） | 0.450 / 0.388 / 0.336 / 0.370 / 0.366 | 0.370 s | 0.450 s |

- 目標は 1.5 秒。実測は目標内。
- これはプロセスを終了して再起動した値で、OS のファイルキャッシュは purge していない（`sudo` が使えないため）。厳密な意味での再起動直後のコールド起動とは条件が異なる。
- 1 回目の 0.602 秒が最も遅く、2 回目以降は 0.315〜0.373 秒だった。
- 211.4 MB / 100 ページでも、起動から 1 ページ目表示まで 0.45 秒（p95）だった。

## コアのオープンとページ移動

### オープン（211.4 MB / 100 ページ）

6 回実行し、最初の 1 回をウォームアップとして除外した 5 回の値。

| 区間 | 中央値 | p95 | 最小 | 最大 |
| --- | --- | --- | --- | --- |
| 中央ディレクトリのスキャン＋100 エントリの一覧構築 | 0.844 ms | 0.856 ms | 0.816 ms | 0.856 ms |
| 1 ページ目の抽出＋デコード（maxPixelSize 2048） | 18.678 ms | 21.024 ms | 18.375 ms | 21.024 ms |
| オープン開始から 1 ページ目デコード完了まで | 19.523 ms | 21.842 ms | 19.221 ms | 21.842 ms |

- デコード結果は 1400 × 1900。ベンチプロセスの常駐メモリは 90.9 MB。
- 目標は「200 MB / 100 ページの 1 ページ目まで 2 秒」「ページ一覧 3 秒」。コア処理は目標内。
- アプリ全体では、上記の起動計測（211.4 MB で 0.370 秒中央値 / 0.450 秒 p95）が UI を含む実測。

### ページ移動（アプリ UI）

`acceptance-100pages.zip` を開き、← キーを 30 回送り、AX のページ画像ラベルが変わるまでの時間を測った。1 回目は初回の先読みを含む。

| 項目 | 実測 |
| --- | --- |
| 回数 | 30 回（1 → 31 ページ） |
| 中央値 | 0.025 s（25 ms） |
| p95 | 0.045 s（45 ms） |
| 最小 / 最大 | 0.014 s / 0.099 s |
| 1 回目 | 0.099 s |

### ページ移動（コアのみ）

100 ページを 5 周し、最初の 1 周をウォームアップとして除外した 400 回の抽出＋デコード。

| 項目 | 実測 |
| --- | --- |
| デコード回数 | 500 回（計測対象 400 回） |
| 中央値 | 18.889 ms |
| p95 | 25.330 ms |
| 最小 / 最大 | 17.532 ms / 50.942 ms |

- 目標は p95 150 ms。アプリ UI の 45 ms、コアの 25.330 ms とも目標内。
- コア計測後のベンチプロセスの常駐メモリは 367.8 MB だった。これは 1 つのプロセスで 500 回デコードした影響を含み、アプリの常駐メモリとは条件が異なる。

## 6000 × 9000 JPEG のメモリ

### ベンチ（1 枚を maxPixelSize 2048 でデコードし、CGContext に描画）

| 項目 | 実測 |
| --- | --- |
| 入力 JPEG | 1.3 MB、6000 × 9000 |
| デコード結果 | 1365 × 2048 |
| 常駐メモリ（前 → 後） | 7.2 MB → 51.9 MB |
| phys footprint（前 → 後） | 3.1 MB → 18 MB |
| phys footprint ピーク | 44.8 MB |

### アプリ（`large-6000x9000.cbz` を開いて 4 秒後）

| 項目 | 実測 |
| --- | --- |
| RSS | 103.3 MB |
| phys footprint | 32 MB |
| phys footprint ピーク（プロセス起動から） | 57 MB |

- 目標は常駐 250 MB / ピーク 400 MB。実測は目標内。
- アプリのウインドウは 633 × 520 pt、ディスプレイは Retina（表示スケール 2）。ページは表示領域に合わせてダウンサンプルされる。

## 開閉 100 回

### アプリ UI

`launch.cbz` を Open Recent から 100 回開いた（各回の間に 0.08 秒）。`footprint -p` の値。

| 項目 | 前 | 後 |
| --- | --- | --- |
| phys footprint | 25 MB | 25 MB |
| phys footprint ピーク | 27 MB | 29 MB |

- 100 回の開閉で常駐は増えず、ピークも 29 MB に収まった。
- 開閉のたびにページ位置が保存され、タイトルは同じアーカイブを指したままだった。

### コア（1 イテレーションごとに autorelease pool を破棄）

`--open-close-sync` で `launch.cbz` を 100 回、オープン＋スキャンした。

| 項目 | 実測 |
| --- | --- |
| phys footprint 開始 | 1.7 MB |
| 10 回目 | 2.5 MB |
| 20〜100 回目 | 2.7 MB（横ばい） |
| phys footprint 終了 / ピーク | 2.7 MB / 2.7 MB |
| 常駐メモリ終了 | 11.3 MB |

参考：同じ 100 回を 1 つの async タスク内で繰り返す `--open-close` では、phys footprint が 1.8 MB から 11.1 MB へ増えた（デコードなし）。1 イテレーションあたり約 0.08 MB で、autorelease pool がタスク終了まで破棄されないことによる増加と判断した。アプリのオープンは実行ループごとに pool が破棄されるため、UI の 100 回計測（25 MB → 25 MB）をリーク判定に使う。コアの計測は `--open-close-sync` の横ばいを根拠とする。

## 破損サンプル 10 種

| サンプル | 結果 |
| --- | --- |
| 空ファイル | `ArchiveError.cannotOpen` |
| ランダムバイト | `ArchiveError.cannotOpen` |
| ZIP でないテキスト | `ArchiveError.cannotOpen` |
| 先頭半分に切り詰め | `ArchiveError.cannotOpen` |
| 中央ディレクトリのシグネチャ破壊 | `ArchiveError.cannotOpen` |
| ローカルヘッダのシグネチャ破壊 | `ArchiveError.noImages` |
| CRC 不一致（保存エントリのデータ 1 バイトを破壊） | オープンは成功。ページ取得で `ArchiveError.checksumMismatch("page.jpg")` |
| 暗号化フラグ付きエントリ | `ArchiveError.encrypted` |
| 画像なし（テキストのみ） | `ArchiveError.noImages` |
| 壊れたネスト zip | `ArchiveError.noImages`（壊れた内側を読み飛ばす） |

- 10 種すべてでクラッシュしなかった（`corrupt.crash=none`）。
- 実暗号化 ZIP（`zip -P`）をアプリで開くと、シートに「The archive contains encrypted entries.」が表示された。

## ローカライズ

- String Catalog は 27 キー。開発言語は en、ja を追加した。ビルド後の `ja.lproj/Localizable.strings` に 27 キーが入ることを確認した。
- `-AppleLanguages '(en)'` / `'(ja)'` と `-AppleLocale` を付けて起動し、次を確認した。
  - 英語：File / Open… / Open Recent / Delete All / About ComicsViewer2 / Quit ComicsViewer2、オープン失敗シート、ステータス行。
  - 日本語：ファイル / 開く… / 最近開いたファイル / すべて削除 / ComicsViewer2 について / ComicsViewer2 を終了、シート「アーカイブを開けません」、ステータス「画像をデコードできません: bad.jpg」。
- `ArchiveError` は Core の型のままにし、UI 側の `L10n` で文言に変換した。
- ページ位置・最近ファイルなどの設定値はローカライズしない。

## アクセシビリティ

AX API で取得した値（英語 / 日本語）：

| 要素 | 英語 | 日本語 |
| --- | --- | --- |
| ページ画像 | `Page 1 of 2` | `全 2 ページ中 1 ページ目` |
| スライダー | ラベル `Page`、値の説明 `1 / 2` | ラベル `ページ`、値の説明 `1 / 2` |
| ページ番号 | ラベル `Page number`、値 `1 / 2` | ラベル `ページ番号`、値 `1 / 2` |

- キーボードだけで、←（次ページ）、→（前ページ）、↓（次のページセット）、↑（前のページセット）、Cmd+O（開くパネル）、Cmd+Q（終了）を確認した。
- ページ 1 で →、最終ページで ← を押しても移動しない（端で停止）ことを確認した。
- VoiceOver の実際の読み上げは自動化できないため、**ユーザー確認待ち**。上記は AX ツリーのラベルと値の確認まで。

## エラー表示

| ケース | 表示 | 確認方法 |
| --- | --- | --- |
| ZIP でないファイル | シート「Could not open archive / The archive could not be opened.」 | 起動引数で開く |
| 壊れた zip（切り詰め） | シート「Could not open archive」 | 起動引数で開く |
| 画像なし | シート「The archive contains no images.」 | 起動引数で開く |
| 暗号化 ZIP | シート「The archive contains encrypted entries.」 | 起動引数で開く |
| ページのデコード失敗 | ステータス行「The image could not be decoded: bad.jpg」 | 混合アーカイブでページ移動 |
| CRC 不一致 | ステータス行「The entry checksum does not match: 1.jpg」 | 保存エントリの 1 バイトを破壊 |
| ページエラーの解除 | 壊れたページから正常ページへ戻すとステータス行が消える | 混合アーカイブ |
| オープンエラーの解除 | OK でシートを閉じ、Open Recent から正常なアーカイブを開くとシートが残らない | 手動 |

- オープン失敗時は直前のアーカイブと表示を維持する（`ViewerModel` の自動テストで確認）。
- シート表示中はキーボードのページ移動を処理しない。

## 見た目・環境

- アイコン：`Assets.xcassets/AppIcon.appiconset` に 16〜512 の 1x / 2x があり、ビルド後の `AppIcon.icns` が生成される。Dock と Finder の Quick Look でアイコンを確認した。
- ライト / ダーク：システムの外観を切り替えて、両方でウインドウ、スライダー、ステータス行が読めることを確認した。
- Retina：ディスプレイは 2880 × 1864（表示スケール 2）。ページ画像は表示サイズにダウンサンプルされ、スクリーンショット上で破綻がないことを確認した。
- TCC：デスクトップ上のテスト用アーカイブを開くと、macOS の「デスクトップ」フォルダへのアクセス確認ダイアログが表示された。表示後に読み込みが完了した。回避実装は行っていない。これは OS の挙動として記録する。
  - `/tmp` のフィクスチャでは TCC ダイアログは出なかった。
  - ユーザーの環境や TCC の既存設定によって、ダイアログの有無は変わる。**ユーザー確認待ち**。

## 受け入れ #1〜#23

| SPEC # | 結果 | 根拠・備考 |
| --- | --- | --- |
| 1 | 確認済み | Debug / Release / Universal 2 のビルド成功。Bundle ID は `net.wizard-limit.comicsviewer2`。テストは 77 件成功。arm64 で起動。x86_64 は Rosetta 上で起動しページ表示まで確認 |
| 2 | 確認済み | タイトルが `ComicsViewer2 - <絶対パス><ページ内パス>` になることを AX と目視で確認 |
| 3 | 自動テストで確認済み | 辞書順、サブディレクトリ、ネスト挿入、深さ 4、`.cbz` 非再帰（M1-3 のテスト） |
| 4 | 自動テスト＋目視 | 縦長 2 ページが見開きになり、現在ページが右、次ページが左（2｜1）になることを確認 |
| 5 | 自動テストで確認済み | 横長・正方形・最終ページは単独（M1-3/M1-4 のテスト） |
| 6 | 確認済み | 左半分クリックで次のページセット（1 → 3 / 6）、右半分クリックで前（3 → 1 / 6） |
| 7 | 確認済み | ← → ↑ ↓ の移動と端での停止。Cmd+O / Cmd+Q も確認 |
| 8 | 自動テスト＋目視 | ページ 1 でスライダーのつまみが右端。値の反転マッピングのテストあり |
| 9 | 確認済み | 未オープン時は「— / —」でスライダー無効 |
| 10 | 自動テスト＋M1-5 の手動確認 | 最近 20 件、重複先頭、絶対パス、21 件目で最古削除。M1-6 では絶対パスの表示を再確認 |
| 11 | 自動テスト＋M1-5 の手動確認 | Delete All で履歴とページ位置を削除し、再起動後も復活しない |
| 12 | 確認済み | `launch.cbz` を再度開くと前回の 3 / 4 ページが復元された。範囲外は 1 ページ目（自動テスト） |
| 13 | 自動テスト＋M1-5 の手動確認 | ウインドウ位置・サイズの復元と画面外のクランプ |
| 14 | 確認済み | 壊れた zip / ZIP でない / 画像なし / 暗号化のシート。直前の表示維持は自動テスト |
| 15 | 自動テストで確認済み | 壊れたネスト zip を読み飛ばす |
| 16 | 確認済み | デコード失敗と CRC 不一致でステータス行を表示し、閲覧を継続。正常ページに戻すと消える |
| 17 | 自動テストで確認済み | CP932 名と UTF-8 フラグ付き名の両方（M1-2/M1-3） |
| 18 | 確認済み（実測） | 起動 0.340 s / 211.4 MB で 0.370 s、ページ移動 p95 45 ms（アプリ UI）、常駐 103.3 MB / ピーク 57 MB（6000 × 9000）。Retina で表示確認 |
| 19 | 確認済み | 英語 / 日本語のメニュー、シート、ステータス、アクセシビリティラベル |
| 20 | 一部ユーザー確認待ち | AX ラベルとキーボード操作は確認済み。VoiceOver の実読み上げはユーザー確認待ち |
| 21 | コードレビューで確認済み | ネットワーク API なし。ファイルの書き込みは行わず、設定は `UserDefaults` のみ。Sandbox なし・entitlements なし |
| 22 | 確認済み | 破損 10 種でクラッシュなし。アプリの開閉 100 回で phys footprint 25 MB → 25 MB |
| 23 | 確認済み | JPG は自動テスト。GIF / TIFF / WebP / アニメーション GIF（1 コマ目）/ 未知拡張子 `.xyz` を手動で表示。`.bin` は既知の非画像拡張子として除外 |

## M1-6 終了時の未確認事項

- VoiceOver の実際の読み上げ（ユーザー確認待ち）。AX のラベル・値とキーボード操作までは確認済み。
- 4 GiB 超の ZIP エントリの実データ読み取り（M1-2 から延期。M1-6 でも未実施）。
- 厳密なコールド起動（OS のファイルキャッシュを purge した状態）。`sudo` が使えないため、プロセス終了後の再起動で計測した。
- ZIPFoundation で 70,000 エントリを書き込む時間（読み取り検証のみ）。
- TCC ダイアログの表示・許可は OS とユーザー設定に依存する。今回の環境では表示され、表示後に読み込みが完了した。

---

# 2026-11-20 再計測：オープン所要時間と読み込み中表示

- 2026-11-19 夜に実施したオープン所要時間の計測は破棄し、この節の 2026-11-20 の値だけを使う。
- 環境：macOS 27.2.1（26B131）/ Xcode 27.2（27B52）/ Swift 6.4.2 / Apple M5 / 32 GB / arm64 / Retina 2880 × 1864（表示スケール 2）/ xcodegen 2.46.0
- フィクスチャは `/tmp` 配下に生成し、計測後に削除した。個人パス・ホスト名は含めない。
- 負荷：計測中の 1 分 load average は 1.0〜4.7。パネル計測の一部では一時的に 6.5 まで上がったため、その値は参考として区別する。
- 計測用の区間は `OSSignposter` と `ContinuousClock` で記録した。アプリのログ `OPEN_TIMING` から取得している。
- コールドはプロセスを終了してから `--open` で起動、ウォームは同じプロセスで Open Recent から開いた。各 3 回。3 回の p95 は最大値と同じ。

## フィクスチャ

| 用途 | 規模 |
| --- | --- |
| 小さいサンプル | 4 ページ、259 KiB、200 × 300 JPEG |
| 200 MB / 100 ページ | 100 ページ、211.3 MB、1400 × 1900 JPEG |
| ページ数が多い | 1000 ページ、276 KiB、200 × 300 JPEG |
| 1 ページが大きい | 1 ページ、13 KiB（JPEG 1.3 MB）、6000 × 9000 |
| 改善前後の比較用 | 10,000 ページ、2.7 MB、200 × 300 JPEG |

## 最終実装の段階別時間（ローカル、3 回の中央値 / p95、ms）

### コールド（プロセス終了直後）

| 段階 | 4 ページ | 100 ページ / 211.3 MB | 1000 ページ | 6000 × 9000 |
| --- | --- | --- | --- | --- |
| `CentralDirectoryInspector.inspect` | 0.105 / 0.294 | 0.136 / 0.385 | 0.445 / 0.776 | 0.158 / 0.178 |
| `Archive(url:)` オープン | 0.043 / 0.046 | 0.047 / 0.047 | 0.058 / 0.066 | 0.057 / 0.092 |
| `ArchiveScanner.scan` | 0.297 / 0.302 | 0.394 / 0.447 | 1.774 / 1.893 | 0.310 / 0.535 |
| `open.source`（detached 起動＋inspect＋open＋scan） | 11.907 / 12.139 | 12.004 / 12.203 | 12.421 / 12.475 | 14.020 / 15.397 |
| `PageMetricsStore`（現在＋次ページ） | 1.897 / 2.131 | 4.742 / 6.017 | 28.742 / 28.862 | 1.269 / 1.672 |
| 最初の画像デコード | 3.332 / 3.632 | 48.243 / 50.021 | 6.165 / 6.679 | 98.287 / 104.648 |
| `setPage`（メトリクス cache＋デコード） | 3.406 / 3.707 | 48.372 / 50.172 | 6.268 / 6.800 | 98.417 / 104.741 |
| `open.total`（開始から表示画像の設定まで） | 19.074 / 19.602 | 66.277 / 70.048 | 49.064 / 49.848 | 113.566 / 123.708 |

### ウォーム（同じプロセスで Open Recent）

| 段階 | 4 ページ | 100 ページ / 211.3 MB | 1000 ページ | 6000 × 9000 |
| --- | --- | --- | --- | --- |
| `CentralDirectoryInspector.inspect` | 0.082 / 0.135 | 0.164 / 0.165 | 0.526 / 0.546 | 0.106 / 0.116 |
| `Archive(url:)` オープン | 0.038 / 0.047 | 0.048 / 0.067 | 0.054 / 0.063 | 0.050 / 0.064 |
| `ArchiveScanner.scan` | 0.054 / 0.092 | 0.198 / 0.255 | 1.843 / 1.934 | 0.080 / 0.103 |
| `open.source` | 1.759 / 2.670 | 2.880 / 3.246 | 4.287 / 5.228 | 2.627 / 2.962 |
| `PageMetricsStore`（現在＋次ページ） | 1.226 / 1.467 | 2.264 / 2.467 | 1.888 / 1.997 | 0.746 / 0.775 |
| 最初の画像デコード | 3.296 / 4.050 | 46.733 / 47.435 | 2.507 / 3.016 | 99.220 / 100.711 |
| `setPage` | 3.377 / 4.138 | 46.839 / 47.547 | 2.559 / 3.084 | 99.320 / 100.811 |
| `open.total` | 8.385 / 8.907 | 53.666 / 54.493 | 11.739 / 11.936 | 104.196 / 105.753 |

### Open パネル完了から `ViewerModel.open` 開始まで

| フィクスチャ | パネル完了 → open 開始（中央値 / p95） | パネル完了からの `open.total`（中央値 / p95） |
| --- | --- | --- |
| 4 ページ | 3.635 / 4.688 ms | 15.671 / 19.267 ms |
| 100 ページ / 211.3 MB | 0.044 / 5.226 ms | 67.865 / 80.158 ms |

- パネル計測時の load average は一時的に 6.5 まで上がった。0.044 ms はその影響を含む参考値で、パネル完了から open 開始までの待ちは最大でも 5.2 ms だった。
- アプリ側の `open.total` は、表示画像の設定（`displayImage` の更新）まで。画面の描画完了は別途、読み込み中表示の実機確認で確認した。

## 原因

- ZIPFoundation の `Archive` のイテレータは、エントリごとに中央ディレクトリの情報だけでなく**ローカルファイルヘッダもファイルから読む**。`ArchiveScanner` が `Array(archive)` で全エントリを実体化していたため、ページ数と同じ回数のローカルヘッダ読み取りが発生していた。
- ローカルディスクでは 1 回あたりが小さいため目立たないが、SMB 上のアーカイブでは 1 エントリごとの I/O 待ちが積み上がる。実測では、SMB 上の 10,000 ページ（2.7 MB）で `archive.scan` が **1,131.906 ms**、`open.total` が **1,228.295 ms** だった。SMB 上の 199 ページ（88 MB）でも、改善前の初回に `archive.scan` **1,592.707 ms**、`open.total` **1,851.671 ms** を記録した（改善後の値とはキャッシュ条件が同一ではない）。
- `CentralDirectoryInspector` は名前・フラグ・サイズを既に中央ディレクトリから読んでいる。通常の画像ページでは、この情報だけで並び・分類・ディレクトリ除外ができる。

## 改善

- `ArchiveScanner` は中央ディレクトリの情報から直接ページ候補を作るようにした。`Entry` を必要とするのは、ネスト zip の展開と、拡張子なし・未知拡張子の sniff だけで、その場合だけ対象エントリを解決する。
- ディレクトリ判定用に `CentralDirectoryEntry.isDirectory`（名前末尾 `/` と外部属性）を追加した。
- 拡張子ごとの画像判定を `PageClassifier.ExtensionKind` としてキャッシュし、同じ拡張子で `UTType` を繰り返し引かないようにした。
- 10,000 ページの SMB 上フィクスチャ（新規コピー、load average 1.45〜1.62）での改善前後：

| 段階 | 改善前（旧 `ArchiveScanner`） | 改善後 | 変化 |
| --- | --- | --- | --- |
| `inspect` | 53.948 ms | 53.235 ms | ほぼ同じ |
| `archive.scan` | 1,131.906 ms | 13.271 ms | 約 85 倍高速 |
| `open.source` | 1,188.353 ms | 68.969 ms | 約 17 倍高速 |
| `open.total` | 1,228.295 ms | 105.361 ms | 約 11.7 倍高速（91.4% 減） |

- ローカルの 10,000 ページでも、改善前 `archive.scan` 89.578 ms / `open.total` 130.493 ms から、最終実装 `archive.scan` 13.751 ms / `open.total` 58.240 ms になった（load average 3.8〜4.7）。
- 4 / 100 / 1000 ページのローカル計測では、改善後も `open.total` は 8〜114 ms（ウォーム〜コールド）で、150 ms を超える区間はなかった。

## 読み込み中表示

- `ViewerModel.isOpening` を追加した。`open` の開始で true、成功・失敗の確定で false になる。古いオープンが新しいオープンに追い越された場合は、古い側は状態を変更しない。
- 読み込み中はページ領域の中央に不確定スピナーと「読み込み中…」を表示する。150 ms 未満で終わる場合はちらつき防止のため表示しない。
- 読み込み中は Open… / Open Recent / Delete All を無効化する。
- スピナーは `AXBusyIndicator`、アクセシビリティラベルは「読み込み中」。Open メニューが無効（`enabled=false`）になることも確認した。
- 実機で、200,000 エントリのアーカイブを開いた際のスピナー表示をスクリーンショットで確認した（UI 確認用で、計測値には使わない）。失敗時はスピナーを消してシートを表示する実装は、既存の `isLoading` / `openErrorMessage` の経路を維持している。

## テスト

- `ViewerModelTests` に偽オープナを使った 3 件を追加：
  - 開始→成功で `isOpening` が true → false になる。
  - 開始→失敗で false になり、エラーになる。
  - 連打時に最新のオープンが優先され、古い完了が状態を上書きしない。
- 既存を含め **80 件 / 15 スイート** が成功。
- Debug ビルド、テスト、`ComicsViewer2Bench` の Release ビルドが成功。

## 未確認事項

- 実ユーザーのファイルでの再確認（今回はローカルの合成フィクスチャと、SMB 上の合成 10,000 ページで確認した）。
- 描画完了のピクセル単位の計測。`open.total` は `displayImage` 更新までで、画面への描画は実機の目視確認まで。
- VoiceOver の実読み上げ（スピナーの AX ラベルは確認済み）。
