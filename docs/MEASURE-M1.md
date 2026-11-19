# M1 実測メモ

- 計測日：2026-11-19
- 対象：M1-2「ZIPFoundation スパイク」（SPEC v0.4 §9.1 U-2、§5）
- 状態：M1-2 時点。M1-6 でアプリ全体の受け入れ計測を追記する
- 環境：macOS 27.2.1 / Xcode 27.2 / Swift 6.4.2（Swift 6 言語モード）/ arm64 / xcodegen 2.46.0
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

## 未確認事項

- 4 GiB 超の実エントリ（承認済みの延期）。
- 実際に暗号化された ZIP の挙動。今回はフラグだけを立てた合成エントリで確認した。
- アプリ全体の起動時間、UI のページ移動、6000 × 9000 JPEG のメモリ、Retina、TCC、VoiceOver。M1-6 で確認する。
- ZIPFoundation の書き込みで 70,000 エントリを作る時間（今回は読み取り検証用に最小 ZIP ライタで作成）。
- `pathEncoding` を使わずに `entry.path` だけで CP932 を読む方法（文字化けするため採用しない）。

## ブロッカー判定

- CP932 名の読み取り：**ブロッカーなし**。`path(using: .shiftJIS)` と `pathEncoding: .shiftJIS` の subscript で動作する。
- ネスト zip：**ブロッカーなし**。メモリ上で深さ 4 まで動作する。
- 性能：**ブロッカーなし**。200 MB / 100 ページ相当の一覧・抽出・デコードは SPEC 目標に十分収まる。
- ZIP64：**ブロッカーなし**。EOCD64・ロケータ・extra field を読める。
- 暗号化エントリの扱い：**M1-3 の実装課題**。ZIPFoundation がエントリを列挙しないため、上記のどちらかの方針を決める必要がある。M1-2 の完了は妨げない。
