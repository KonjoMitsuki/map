# テスト報告

## 2026-12-25　WSL2での検証

Ubuntu 24.04 x86_64、Swift 6.2.3、SQLite 3.45.1。テスト用に生成した座標と一時DBを使用。コマンドの環境変数は [BUILD_GUIDE.md](BUILD_GUIDE.md) に記載。

| 検証 | 結果 |
|---|---|
| `swift test --package-path Packages/MopedCore -c release -j 4` | Releaseビルド成功。XCTest 13件成功、失敗0件 |
| `swiftc -frontend -parse -target arm64-apple-ios17.0 App/*.swift` | Swiftファイル9本の構文解析成功。Apple SDKを使った型検査・リンクは未実施 |
| `actionlint .github/workflows/ios.yml`、`bash -n scripts/build-ios.sh` | actionlint 1.7.12とBashの構文検査で指摘なし |
| プロジェクト設定 | openstep-parserで `.pbxproj` を読み、ターゲット、製品、ローカルPackage参照、両ビルド設定と共有スキームの対応を確認。PythonでXML、Info.plistの用途説明と背景モード、プライバシーマニフェストを解析 |
| M03 地理院の接続 | `https://cyberjapandata.gsi.go.jp/xyz/{std,pale}/10/909/403.png` の各1件にHEADを送信し、両方ともHTTP 200、`image/png`。出典：[国土地理院](https://maps.gsi.go.jp/development/ichiran.html)。画面描画は未確認 |
| 原本・除外設定 | 原本と最新仕様の機能IDは各30件で一致。`git check-ignore` で個人設定、証明書、GPX、DB、バックアップなどの例を確認 |
| `bash scripts/build-ios.sh` | `xcodebuild: command not found`（終了127）。iOSビルド開始前に停止。IPAは未生成 |
| GitHub Actions・実機 | WSLでの初回検証時はリモート未設定。接続後のビルド結果は次節を参照。実機と署名環境は未接続 |

## 2026-12-25　GitHub Actionsでの検証

公開リポジトリの `ci/ios-build-7e07075` で標準の `macos-26` ランナーを使用。`main` との最初の差分は、SSHでのプッシュから実行するためのワークフローだけ。

| 実行 | 結果 |
|---|---|
| [初回：55ba94b](https://github.com/KonjoMitsuki/map/actions/runs/51710370280) | SHA-256リポジトリのチェックアウト成功。共通パッケージのコンパイルで `CGSize.zero` の参照と `CGRect` の型検査に失敗し、iOS向けビルドの前に停止 |
| 修正後のWSL | `swift test --package-path Packages/MopedCore -c release --filter ProjectionTests` でM03・A02の2件が成功 |
| [2回目：7d3d8e6](https://github.com/KonjoMitsuki/map/actions/runs/51710654974) | Xcode 26.6。macOSで共通テスト13件成功。シミュレータ向けビルドは `FlatRenderer.swift` の倍率の型変換で失敗。実機向けビルドは未実施 |
| [3回目：f7c6f0a](https://github.com/KonjoMitsuki/map/actions/runs/51711038615) | Xcode 26.6。共通テスト13件成功、失敗0件。シミュレータ向けDebug・実機向けReleaseの両方が成功。`iphoneos`、背景モードの `location`、arm64、ZIPの整合性と実行ファイルの格納場所を確認し、未署名IPAをアップロード |

成果物 `MopedMap-unsigned` の保存期間は1日。外側のZIPを展開した後の `MopedMap-unsigned.ipa` のSHA-256は `22aa7fffb84f2f96bea1eff199a28c2a33c4406aec031b18033a2cd4121e296e`。この値は3回目のビルドに対するもので、再ビルド時には変わり得る。

シミュレータでの起動と画面撮影は、検証用ブランチ `ci/simulator-shot` の別ジョブ（[run 51713779865](https://github.com/KonjoMitsuki/map/actions/runs/51713779865)）でも試したが、macOSランナーを確保できず15分の待機後に失敗した。シミュレータでの起動、署名、実機への導入と測位、再署名後のデータ保持は未検証。

## 自動テストの対応表

`Packages/MopedCore/Tests/MopedCoreTests/` 内のテスト。`TrackTests` 3件、`JournalTests` 8件、`ProjectionTests` 2件。

| ID | ケース | 確認した内容 |
|---|---|---|
| E01 | `testE01PauseAndLateDeliveryNeverBridgeSegments` | 休止中の遅延点を除外し、再開地点へ線を引かない。終了後は再開不可 |
| E05 | `testE05GapsJumpsAndPoorAccuracyDoNotInflateDistance` | 欠測、精度不良、位置の飛び、静止を含む距離・時間・平均速度 |
| E05 | `testE05RejectsInvalidStaleDuplicateAndFuturePoints` | 無効座標・精度、時刻逆転、重複、未来の点を除外 |
| E02・S01 | `testE02S01RelaunchPreservesCommittedBatchAndMarksItInterrupted` | DBを開き直して未終了セッションを一度だけ中断扱いにし、点と背景受信数を保持 |
| E01・S01 | `testE01S01RejectsSecondStartStaleCallbacksAndActiveDeletion` | 二重開始、古い記録への追記、記録中の削除・書き出しを拒否 |
| E02・S01 | `testE02S01BatchAndCountersRollBackTogetherOnWriteFailure` | SQLiteの更新を意図的に失敗させ、測位点・集計の両方が戻り、再試行できることを確認 |
| E03・E04 | `testE03E04EachTripAndGapHaveIndependentLines` | 走行間と欠測区間を分離し、削除は対象の軌跡だけに反映 |
| A01・A02・S02 | `testA01A02S02BackupRoundTripAndIdempotentImport` | ピン、線、GPSの往復、二重復元、メモ削除 |
| S02 | `testS02ConflictRollsBackEarlierInserts` | 既存メモとの競合で、それ以前の追加も取り消す |
| S02 | `testS02UnknownFormatAndInvalidCoordinatesAreRejected` | 未知の形式と不正な緯度を拒否 |
| S02 | `testS02IncompleteOrOutOfRangeBackupLeavesJournalEmpty` | 測位点が不足したデータ、異常な日時の復元を拒否 |
| A02 | `testA02PointReturnsToSameCoordinateAfterPanAndZoom` | 2D表示で移動・拡大・逆変換しても座標のずれが1 mm未満 |
| M03 | `testM03TileBoundsAndDateline` | 日付変更線付近のタイル番号、ズーム上限、画面中央の被覆 |

## 次の受入試験（すべて未実施）

試験結果には機種、OS、Xcode、署名方式、合否、時刻差、件数のみを記録する。個人の位置・アカウント・端末IDを記載しない。移動中は操作せず、停車後に確認する。

| 試験 | 手順と判定条件 |
|---|---|
| 起動 | シミュレータで初回起動し、地図が表示されることを確認する。iPhoneでは署名・導入後にアイコンから起動し、同じ操作を確認する |
| M01・E01 | 初回起動時は自動で許可を求めないことを確認。現在地を押し、許可・拒否・おおよその位置・設定変更を試す。記録なしの追従を解除でき、地図を動かしても記録は続くこと |
| E02・S01 | 前景で記録を開始し、最初の有効点を待つ。ロック時刻を控えて安全な場所を徒歩で5分以上移動。解除後に終了し、背景受信点数とJSONの `samples[].fix.time` を確認。ロック区間内に複数の測位点があり、復帰直前・直後だけに偏っていないこと。画面消灯、アプリ切替、低電力時を別に試す |
| E01・E02 | 休止して移動し再開。休止中の点や直線補間がないこと。記録中の権限取り消しとアプリ終了も試し、前者は画面上、後者は次回起動時に中断を判別できること |
| M02・M03・M06・M07 | Appleの検索中・選択中に地理院標準・淡色・白地図へ切替。検索結果の漏れ、遅着、二重記録がなく、中心・概算縮尺・レイヤー・追従が保たれること。機内モードでエラーと白地図への切替を確認 |
| A01〜A04 | ピンと禁止・注意の線を登録。ズーム・移動・地図切替・再起動・編集・削除と、明暗両方での出典と視認性を確認する |
| E03〜E05・S02 | 複数の記録を白地図と通常地図で表示し、期間と単独選択を確認。「ファイル」に書き出し、別のテスト用保存先で復元し、内容、件数、重複、競合を照合する |
| 無料署名 | 更新前にテストデータを退避。プロファイル更新と上書き導入を分け、再起動、データ保持、許可、E02を再確認する。署名期限切れ後の復旧も別に記録する |

## 2026-12-26 表示範囲の復元

M03・M06: 手動移動後の表示範囲の再読込、破損・不正値・欠落を扱う共通テストを追加。実機での再起動と地図切替の確認は別途必要。

実行: Debian 13 / Swift 6.2.3、共通テスト15件成功・失敗0件（追加2件）。

## 2026-12-26 検索地点の目的地指定

M02・M07: 合成検索地点でプレビュー、確定、差替え前のキャンセル、解除、他背景での破棄を検証する。実機のApple検索と地図UIは未確認。

実行: Debian 13 / Swift 6.2.3、共通テスト17件成功・失敗0件（追加2件）。開発ブランチに限ってコードのpush時に既存のmacOSビルドを起動。

## 2026-12-26 Phase 0 受入試験の追加

Linux上でアプリ・UIテストSwiftコードの構文、プロジェクト設定・スキーム、ワークフローおよびシェルの構文を確認。iPhoneシミュレータの実行結果はCIで確認するまで未確認。実端末での署名・ロック中受信・再署名後のデータ保持は未確認。

**実機を使う残りの試験**（本人の位置やバックアップをリポジトリに載せない）:
1. 署名して起動し、テスト用メモと短い走行記録を1件ずつ作る。端末側でバックアップを取る。
2. 安全な徒歩移動で、記録開始後に画面をロック。解除後に記録を終了し、履歴の有効点・背景受信数・欠測を確認する。中断・権限変更は別に試す。
3. 同じ実効App IDの上書き／再署名後、メモ・走行の件数と内容を端末内で比較する。証明書や位置履歴を共有する必要はない。

[先行CI](https://github.com/KonjoMitsuki/map/actions/runs/51879538919) はarm64ランナーを取得できずジョブ未開始。コンパイル・テストの失敗ではない。開発ブランチだけ公開repo用の[標準Intelランナー](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)で再試験する。

## Phase 0 検証の節目（2026-12-26）

対象: `10f7ce4`、[GitHub Actions 実行結果](https://github.com/KonjoMitsuki/map/actions/runs/51881322110)。
初回のarm64ホストは割当失敗し、ビルド自体が未実行だった。GitHubの記録:
“The job was not acquired by Runner of type hosted even after multiple attempts” /
“Due to capacity constraints, jobs targeting macOS arm64 runners may experience longer queue times.”

| 種類 | 環境 | 実測 |
|---|---|---|
| 共通テスト | Debian・Swift 6.2.3 / GitHub標準macOS Intel・Xcode 26.6 | 各17件成功、失敗0件 |
| シミュレータ | Intelホスト上のiPhone 17 Pro | Debugビルド成功。実際のUIから記録開始→休止→再開→保存→履歴を確認、強制終了からの中断表示、白地図設定の再起動復元の3件すべて成功 |
| 配布物 | iPhoneOS Release（arm64） | ビルドと未署名IPA検査成功。ホストCPUと端末用arm64バイナリは別。外側のZIP 442,843バイト、SHA-256 `4be0dbc187980384d5a7748c6d25ee6a7675e2cdefcf08105b9f002acf221516` |
| 実際のiPhone | 未試験 | 署名・初回起動、ロック中の測位、権限変更、再署名／更新後の保存内容を本人の端末で照合する。合成位置のUIテストでこれらを代替しない |

[ダウンロード（GitHubログインが必要）](https://github.com/KonjoMitsuki/map/actions/runs/51881322110/artifacts/17885729619) は2026-12-27 11:15 JSTまで。外側のZIPを展開して `MopedMap-unsigned.ipa` を取り出す。そのままインストールはできない。
M02の検索→目的地指定、手動カメラ位置の再起動復元は共通ロジックの試験とiOSビルドまで。実際の検索サービスや地図ジェスチャーを対象とした自動UI試験は今回の3件に含まない。

## 2026-12-26 A02 囲み・マーカー

Linux / Swift 6.2.3: 共通19件、失敗0件。最初の試験では生成直後と復元後のメモ全体の厳密比較で1件失敗。保存仕様の日付を1マイクロ秒以内で、ID・ツール・点列・色・幅を完全一致で個別検査するよう修正し、同じバックアップの追加復元が0件になることも確認した。閉じた囲みの往復、閉じ直しても点が増えないこと、直線・重複点だけの囲みの拒否、従来の線と半透明マーカーの互換性を検証。実機の描線と見え方は未確認。

## 2026-12-26 A04 注意と回避指定

A02の[Mac CI](https://github.com/KonjoMitsuki/map/actions/runs/51883016442)で共通テストとiOSシミュレータ向けビルドが成功。A04を追加したLinux / Swift 6.2.3では21件成功・失敗0件。急坂だから自動的に回避となるわけではないこと、方向指定が点・閉じた囲みに適用されないこと、開区間の逆向き・条件メモの復元を確認。実機上での照合・現地規制・経路への適用は未確認／未実装。

## 2026-12-26 M03・M07とPhase 1画面受入

A04の[Mac CI](https://github.com/KonjoMitsuki/map/actions/runs/51883646464)は成功。地理院タイルの再試行・白地図への退避後に届く古い失敗を区別するテストを追加し、Linux / Swift 6.2.3で22件合格、失敗0件。マーカーの手描き保存と再起動、手動移動後のピン位置復元を対象にUI試験を追加。実機・本番通信を用いた障害再現は別の試験。

- [地図・編集の初回まとめ試験](https://github.com/KonjoMitsuki/map/actions/runs/51884572675)：共通22件とシミュレータビルド成功。UIはマーカーの描画・切替・再起動とPhase 0の3件が成功、ピンのパン後の位置変化だけ0 ptで失敗（4/5）。その後20分上限に達し、未署名IPAは生成されず。1本指パンと2本指拡大の確定処理を分け、画面更新の待機を付けて同じ判定値で再試験。通常CIの20分は据え置き、節目UI試験のみ最大40分。

### Phase 1 節目（継続中）

[再試験 51887038832](https://github.com/KonjoMitsuki/map/actions/runs/51887038832)は共通22件・アプリのシミュレータ向けビルド成功。UI 4/5：マーカーとPhase 0の3件が成功。パン後の画面上のピン移動の待機がタイムアウトした（`XCTWaiterResult(rawValue: 2)`、期待値1）。再起動後の位置テストに進めず、この版のIPAは未生成。入力・描画位置・アクセシビリティ座標を切り分ける。実機・Googleは[実機受入表](PHASE_ACCEPTANCE.md)参照。

- [対象再試験 51891202269](https://github.com/KonjoMitsuki/map/actions/runs/51891202269)：テスト用ピンの画面描画は **88.54 pt** 右へ移動する一方、アクセシビリティ枠の中心の変化は **0 pt**。テストが参照していたレイアウト枠と実描画の違いを確認した。XCTestがシミュレータのスクリーンショットからピンの色重心を測定し、白地図の単指ドラッグ後15 pt超・再起動後の水平／垂直ずれ4 pt以内を満たした。対象UI 1/1成功（107.990秒）。この単独診断ではIPAは生成しない。実機・VoiceOverの実操作は未確認。

### Phase 2 E04 移動手段の手動登録・累積表示

Swift 6.2.3 Linuxで共通25件すべて合格。追加3件は、記録中の変更拒否・終了後の分類による測位点／集計不変、属性のない旧版JSONと分類済みJSONの復元／競合、期間と手段の積集合・個別履歴の選択を検査。SwiftUIの端末操作はPhase 2節目で別検証、実機は未確認。

- [E04初回のiOS通し試験](https://github.com/KonjoMitsuki/map/actions/runs/51893604372)：Mac共通25件、iOSシミュレータ向けビルド、既存UI5件すべて成功。新規E04は履歴行のタップ後の移動手段コントロールに到達できず、全体5/6。IPAは生成されなかった。OS固有の展開領域に依存せず、明示的な詳細画面＋標準Pickerで再試験する。

- S02 Linux Swift 6.2.3：共通27/27件合格。実際の一時ファイルで、合成の測位点と移動手段を含むJSONを別の空のSQLiteへ復元（1件）、同じファイルを再読込（追加0件）。短い読み取りの連続を欠落なく結合し、容量超過は上限+1バイトで拒否。iOSの「ファイル」画面操作と本人の端末は別試験。

- [履歴詳細画面の初回検証](https://github.com/KonjoMitsuki/map/actions/runs/51896088535)：履歴→詳細→「移動手段」→「自転車」の選択に到達。Pickerのアクセシビリティ値の待機がタイムアウトし保存の成否は未判定。再起動した履歴の読み上げラベルとCI専用端末のSQLite／設定を照合し、見た目だけで保存成功にしない。

- [Phase 2初回の合同UI 51899637910](https://github.com/KonjoMitsuki/map/actions/runs/51899637910)：共通27件成功。E04は履歴を手動分類→再起動→履歴の「自転車」→地図フィルター選択→再起動復元に合格（327.392秒）。S02は「JSONを書き出す」の後でシステムの「保存」ボタンを見つけられずFiles往復は未確認。UIスイートが失敗したため、その後のCIコンテナ内SQLite照合ステップは未実行。安易な保存先選択はせず、別ホスト・初回案内を分けて追試する。

### S02 Files往復（再検証）
[51902675734](https://github.com/KonjoMitsuki/map/actions/runs/51902675734)の単独XCTest 1件成功、171.045秒。実際の「書き出しました。」「0件を追加しました。」まで到達。共通の空DB復元テストと合わせて確認。本人iPhoneやクラウドストレージでは試していない。

### N01 入力のみ（2026-12-26）
Linux共通テスト29件成功（追加2件＝未選択・同一点・背景隔離・原付データ未接続、測位鮮度／精度）。アプリとUIテストのSwift構文確認成功。経路の地点の選択／解除が記録を止めないシミュレータ操作試験を追加。CI・実機操作と実道路の経路計算の結果はまだ含めない。

### N01 有向グラフ（道路データなし）
許可済みと仮定した架空の有向辺に限り、最速候補1件、本人指定による迂回、不明／禁止／逆向きの除外、異常な入力、同着時の再現性を確認。5頂点×12種類の合成グラフについて全240組の始終点で独立した全経路列挙と所要時間／到達不可が一致することを試験。実道路への合法性・到着見込みは未検証。

### N03 合成経路での進捗・音声イベント
N01の試験を含めLinux共通35/35成功。3区間（同じ辺IDの再登場あり）の途中・終点で次の動作／残距離／時刻を照合。同区間の二重読み上げ、不正な辺、時刻逆行、進捗の巻戻し・NaNを検査。端末から音声が出たとする試験ではない。

### N04：合成GPSで連続逸脱と失敗状態を試験
Linux共通38/38。往復しきい値、途中復帰・重複時刻・精度不足・古い点・観測の途切れ、線分の延長線上に外れた点、精度内の境界、日付変更線の跨ぎ、再探索の遅延／失敗／成功を検査。端末でのGPS実測・しきい値調整、経路サービスへの再送やAPI課金は行っていない。

### N07：地図切替と案内終了の境界
Linux共通40/40。対応地図、非対応地図での保留と取消、案内を終えて切替、再計画の準備、未確認の提供元で再開しないことを確認。実経路提供元がないためスマホで案内中に地図を切り替える実地試験は保留。

### N02：架空の禁止道路・曜日・通行方向
Linux共通43/43。高速、自動車専用、車種の明示禁止、不明、本人指定、出典欠落・期限切れ、金曜22:00〜土曜02:00・開始終了境界、未確認時間を含む候補の拒否、逆向きの不通・迂回を試験。実道路の標識・法令・地図データが一致することの検証ではない。

### A04：本人の回避メモを経路に反映する前の検査
Linux共通45/45成功。確定した道路の往路・復路・両方向、注意のみ、版または辺IDの不一致、照合待ち／条件未確認での候補保留を確認。製品画面で実際の道路とメモを結びつけるUI・データはまだ用意していない。

### N01とS02を含む8件の画面試験、12/26
[51904246394](https://github.com/KonjoMitsuki/map/actions/runs/51904246394)：共通29件成功、iOSビルド成功、UIは7/8。新規N01は71.258秒で合格。S02は「このiPhone内」「保存」の操作後20秒以内に完了状態を観測できず失敗したためIPAは生成しなかった。単独時に合格した事実とは区別する。上書き対象の衝突を避けるよう日時付きの一意の提案名とし、システム完了通知の実際のファイル名で同一ファイルの再選択を検証する。待機で完了扱いにしない。

## 統合検証・Phase 4追加の区別

[51907942427](https://github.com/KonjoMitsuki/map/actions/runs/51907942427)：追加ナビ前の8件が同じiPhoneシミュレータ実行で全件成功（1097.369秒）、共通45件成功。S02はテスト用の一意な名前と保存結果の名前全体を照合した。新しい[端末内ナビ](LOCAL_NAVIGATION.md)は別の検証であり、音声が実際に聞こえるか、GPS・画面ロック・署名・再署名後のデータは未確認。

追加ナビでは並走路・未確認道路も測位候補として確認するよう変更した際、架空の道路が斜めに交差する点を「必ず案内が出る」と誤って期待した1件が失敗（53件中1件）。この点は保留、離れた次の測位で復帰、を個別に検証し、合成入力の進行ボタンも曖昧な点で停滞しないよう修正。Linux共通 **53/53成功（0.475秒）**、Swift iOSターゲット構文解析成功。iOSでの型検査・画面試験・実機の聴取試験の代用ではない。

追加版の初回Mac CI [51913397863](https://github.com/KonjoMitsuki/map/actions/runs/51913397863)でSwiftUIの型検査が失敗（property wrapper can only apply to a single variable）。UIテスト・IPA生成には未到達。@Publishedを1プロパティずつに分け、実案内の測位購読も地図追従から分離して再検証する。

## Phase 4追加ナビ版の検証結果

対象 [f0ac26c](https://github.com/KonjoMitsuki/map/commit/f0ac26c38150876302a5f428fcbe69ddbdbd07d05b5aa76affdea3c62e0151e1)。[統合CI 51913862862](https://github.com/KonjoMitsuki/map/actions/runs/51913862862) 成功。macOS上の共通テスト53/53（0.424秒）、iPhoneシミュレータUI 9/9（1040.503秒）。新規の架空コース開始→移動→逸脱・再探索→到着→終了は83.622秒。Release iphoneos arm64ビルドも成功。音源が人間に聞こえたこと、実道路パックや現地GPS、本人の端末での署名と動作は、このCIからは確認できない。

[追加版未署名IPAのartifact](https://github.com/KonjoMitsuki/map/actions/runs/51913862862/artifacts/17900800708)（2026-12-27 16:57:29 JSTまで）。ZIPと配布digestは照合一致。IPA 698,588 bytes、SHA-256 `2e5737ac69b4e7ce3313fab08fc8daccfae5d13e718dec778754445a354b4007`。Bundle ID、バージョン、実行ファイルarm64、ZIP整合性を独立に確認した。歴史的なPhase 4節目版とは別のファイル。
