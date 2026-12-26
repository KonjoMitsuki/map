# 各フェーズの実装とiPhoneでの確認方法

これは初期リリース目標（Phase 0〜4）の**開発用チェックポイント**。後の段階が前の段階の実装を含む。最初の節目にも地図編集などの先行部品があるので、厳密に画面を限定した5製品ではない。[仕様とID](SPEC.md)／[進捗と受入](ROADMAP.md)／[試験の実測](TEST_REPORT.md)／[日ごとの変更](DEV_LOG.md)／[実機チェック表](PHASE_ACCEPTANCE.md)。

|端末で試したいこと|節目（コミット）|状態|
|---|---|---|
|地図と走行記録|[Phase 0 · 342f95e](https://github.com/KonjoMitsuki/map/commit/342f95e3c1b2743486170dd67adffb38b8222259897afff434c6f25164be4172)|地図・記録画面あり。ロック／再署名は実機確認待ち|
|書き込みと地図切替|[Phase 1 · 6183f5d](https://github.com/KonjoMitsuki/map/commit/6183f5dc3e21046c1861fad3b5bf41e441f35450a702e96ebff5a46d803ddd33)|4種類の背景。Googleは未接続|
|走行の分類・バックアップ|[Phase 2 · 6f200a7](https://github.com/KonjoMitsuki/map/commit/6f200a7bdd8f554c22fcd726eebcee3f6fdf9961aaa16140691b144bb63c142d)|履歴の分類、白地図のフィルター、Filesの往復をシミュレータで確認|
|出発地と目的地を選ぶ|[Phase 3 · 34a2a70](https://github.com/KonjoMitsuki/map/commit/34a2a70dc7b879404332d2a3070e3b23b969162835d54d8fe514cacc70ba6f2d)|端末内で入力可能。道のり・到着時刻・音声の実案内は未提供|
|原付用の規制判定|[Phase 4 · 8440bb5](https://github.com/KonjoMitsuki/map/commit/8440bb599e9540880a0a78028205378f466f502ccb34d21f4246446d34ccc35f)|合成道路での判定を追加。実在の原付道路の案内は未提供|

## まず、IPAの扱い

各節目とも表示版 **0.0.0**、ビルド **1**、Bundle ID **org.example.MopedMap**。IPAのファイル名にあるPhase番号とコミットで判別する。同じIDのため、5つのアイコンとして並ぶことは想定していない。**未署名IPAをタップするだけではインストールできない。** 本人側で有効な開発署名・端末用プロビジョニングが必要。署名情報を他人へ渡したり、このリポジトリへ入れたりしない。[ビルド・端末導入の注意](BUILD_GUIDE.md)を参照。

過去版へ戻してデータが読めなくなるリスクがある。消してから入れ直さず、必要な記録は事前に **履歴 → バックアップと復元 → JSONを書き出す** で退避し、実験用の少量データから試す。書出JSONには位置情報が入るので共有しない。最初の試験は停車中に行う。

## Phase 0：走行を記録する土台

**M01・E01・E02・S01。** アプリ内の地図と現在地追従、ユーザー補助に対応した記録操作、SQLite保存・中断検出を実装。記録開始・一時停止・再開・終了はナビから独立し、一時停止した前後を軌跡の線でつながない。

**試すには：** 地図で「記録開始」→位置情報を許可→一時停止→再開→終了して履歴に保存。アプリを開き直し履歴を確認する。画面ロック後の測位は合成試験で代用していない。[実機チェック表](PHASE_ACCEPTANCE.md)で別に試す。

**実装：** [LocationRecorder.swift](../App/LocationRecorder.swift)／[MapScreen.swift](../App/MapScreen.swift)／[Journal.swift](../Packages/MopedCore/Sources/MopedCore/Journal.swift)／[Track.swift](../Packages/MopedCore/Sources/MopedCore/Track.swift)。[CI](https://github.com/KonjoMitsuki/map/actions/runs/51881322110)：共通17件・シミュレータUI 3件成功、arm64未署名IPA生成。本人のiPhoneでの更新・強制終了後の動作、電池・再署名は未確認。

## Phase 1：背景を替えても自分の情報を維持する

**M01〜M03・M06・M07・A01〜A04・S01。** Apple、地理院標準／淡色、開拓白地図を切替。手動で移動した表示範囲とレイヤーを再起動後に復元する。Apple地名検索のプレビューと確定した目的地は区別し、他の背景で外部地点を流用しない。本人のピン、線、囲み、半透明のマーカー、注意／回避と対象方向を保存できる。

**試すには：** 停車中にピンまたは線を保存→白地図に切替→自分で地図をずらす→アプリを開き直す。地図上の同じ位置に印があり、自分で選んだ縮尺が保たれるか見る。検索はApple背景で使い、候補を選んでから「目的地にする」を押す。

**実装：** [MapCoordinator.swift](../App/MapCoordinator.swift)、[MapRenderer.swift](../App/MapRenderer.swift)、[地図・編集シート](../App/MapPanels.swift)、[ViewportBookmark.swift](../Packages/MopedCore/Sources/MopedCore/ViewportBookmark.swift)。共通22件成功。[ピンの画像照合](https://github.com/KonjoMitsuki/map/actions/runs/51891202269)で88.54 ptの手動移動と再起動後4 pt以内を確認。既存5画面が同時に通った[後続CI](https://github.com/KonjoMitsuki/map/actions/runs/51893604372)では、別の新規Phase 2試験が失敗しており、run全体は合格ではない。Google、屋外での方位・縮尺・通信障害復旧は未確認。

## Phase 2：走行に手段を付け、ファイルで退避する

**E01〜E05・S01・S02。** 走行の履歴、時間・距離・平均速度、個別／累積の軌跡を表示。履歴の走行詳細から「自転車」「原付」などを本人が選ぶ。地図の期間と移動手段は両方を満たす走行で絞り込む。古い走行は未分類とし、GPS速度から車種を推定しない。JSON復元は追加式で、既存の同一データを重複させない。32 MiBを上限とする。

**試すには：** 合成または短い記録を保存→「走行履歴・メモ・バックアップ」→走行の詳細で手段を選ぶ→地図のレイヤーで同じ手段を選ぶ。次に「バックアップと復元」→「JSONを書き出す」→「このiPhone内」→同じファイルから復元。同一状態なら「0件を追加しました。」となる。自分の実データを消して試す必要はない。

**実装：** [LibrarySheet.swift](../App/LibrarySheet.swift)、[Library.swift](../App/Library.swift)、[BackupFileInput.swift](../Packages/MopedCore/Sources/MopedCore/BackupFileInput.swift)。共通27件。[E04の画面試験](https://github.com/KonjoMitsuki/map/actions/runs/51899637910)：分類・フィルターの再起動後の保持に合格（同runのFilesは失敗）。[S02修正後の試験](https://github.com/KonjoMitsuki/map/actions/runs/51902675734)：Filesの往復が171.045秒で合格。空DBへの移植は共通テストで確認。実走距離、長期履歴の性能、クラウド保存先は未確認。

## Phase 3：経路の地点と、案内計算を分ける

**N01・N03・N04・N07。** 製品画面では地図上の「経路の地点」から現在地、自分のピン、地図中央を選べる。現在地は選択時点の値。古い・精度不足の測位は採用しない。Appleで確定した目的地は他の背景へ移さない。出発・目的地が同じならそう表示し、規制データ未接続なら経路やETAを表示しない。

**試すには：** 「経路の地点」→中央を出発地にする→同じ中央を目的地にすると「出発地と目的地が同じです」。閉じて地図を手動でずらし、異なる目的地を選ぶと道路データがない旨が表示される。これは探索失敗の隠蔽ではなく、架空のルートが出ない設計。

**現在は合成データでのみ試せる部分：** [OfflineRouting.swift](../Packages/MopedCore/Sources/MopedCore/OfflineRouting.swift)は許可済み有向辺から最速候補1件を探す。[GuidanceProgress.swift](../Packages/MopedCore/Sources/MopedCore/GuidanceProgress.swift)は右左折・残距離・到着時刻と重複しない読み上げイベントを返す。[DeviationMonitor.swift](../Packages/MopedCore/Sources/MopedCore/DeviationMonitor.swift)は新しく精度の良い連続測位で逸脱を判定。再探索失敗は案内不能で止める。[NavigationMapGate.swift](../Packages/MopedCore/Sources/MopedCore/NavigationMapGate.swift)は非対応背景への変更を保留。Linux共通40件成功。240組の始終点で独立した全経路列挙と計算が一致。実音声・Bluetooth、実走での逸脱判定しきい値、実際の道とGPSの照合は未確認。

## Phase 4：通れない道・分からない道を区別する

**N02・A04。** [MopedEligibility.swift](../Packages/MopedCore/Sources/MopedCore/MopedEligibility.swift)は高速・自動車専用・車両別禁止・曜日／時間帯・未確認・出典期限切れを分ける。JSTで日付を跨ぐ閉鎖を判定し、通行可否の確認範囲を超える時間の候補は除外する。[UserRoadExclusions.swift](../Packages/MopedCore/Sources/MopedCore/UserRoadExclusions.swift)は本人の回避指定と、版・形・方向を確認した道路を照合する。未照合や自由記述条件は無視せず候補を保留。単なる注意メモは勝手に通行禁止にしない。

**iPhoneで見えること：** Phase 3の地点選択は使えるが、実道の案内機能を解放する変更ではない。「一般車で通れる」「地図に道が描かれている」だけでは、第一種原付で通れると判定しない。規制のケースを再現するにはリポジトリの共通試験を使う。架空の道路を本人の周辺道路として表示しない。

**試験：** Linux共通45件成功。金曜22:00〜土曜02:00、逆走、本人の回避方向、道路版違い、無効・未知の情報、迂回できない場合を確認。実際の標識・二段階右折・工事規制・対象地域の網羅性・実地の安全性は未検証。外部契約・料金・実道路を取り込む前に[候補と承認事項](ROUTING_OPTIONS.md)を確認する。

**更新：N01シミュレータ実測。** [8件同時のUI試験](https://github.com/KonjoMitsuki/map/actions/runs/51904246394)でN01地点選択／記録継続は71.258秒で合格（全体7/8）。S02は「保存」を押した後のシステム完了を同runでは確認できず、当該runにIPAはない。Phase 2単独試験の成功と区別する。

要求から設計・DB・試験までのつながりは[ソフトウェア工学文書一式](engineering/README.md)を参照。

## Phase 4追加版（5本の節目IPAとは別）

[端末内ナビの操作、実装、制限](LOCAL_NAVIGATION.md)。集約CI [51907942427](https://github.com/KonjoMitsuki/map/actions/runs/51907942427) は追加ナビ前の共通45/45・画面8/8成功。新しいコードの検証と混同しない。

**追加ナビ版の最終検証：** [CI実測・SHA照合](TEST_REPORT.md)：共通53/53、iPhoneシミュレータUI 9/9成功。未署名IPA生成済み。実機と実道路の検証は未実施。
