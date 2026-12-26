# 構造化設計：内部・DB・ファイル・プログラム仕様

## SC-RESTORE：P3.2のStructure Chart

**箱はモジュール、辺は上位から下位への呼出。** DFDの矢印を転記したものではない。戻り値をラベル内の「戻」で示す。処理の繰返し・分岐、データ結合（D7、D13、D14）および制御結合（復元確認、失敗）を区別する。SwiftのTaskを境界としてJournal actorへ処理を渡す。

~~~mermaid
flowchart TD
  UI["M1 BackupView"] -->|"URL / 戻:D7"| READ["M2 BackupFileInput.read"]
  UI -->|"復元確認とD7 / 戻:D14"| IMP["M3 Journal.restore"]
  IMP -->|"D7 / 戻:D13"| DEC["M4 JSONDecoder.decode"]
  IMP -->|"更新単位 / 戻:成否"| TX["M5 Database.transaction"]
  TX --> CB["M6 復元クロージャ"]
  CB -->|"各entry / 戻:妥当性"| V["M7 Entry.validate"]
  CB -->|"照合・追加 / 戻:既存値または成否"| DB["M8 Database.fetch / save"]
~~~

この図は[DFD-3](DATA_FLOW.md)のうち復元側の詳細設計。エクスポートや経路計算をこのモジュールの子として混ぜない。

## モジュールIFとデータの所有

|ID・関数／型|責務・引数・戻り値|所有と失敗|
|---|---|---|
|M1 BackupView.read / restore|read(URL)→画面に確認、restore()→完了結果を表示|本人の確認、選択ファイルの一時データ、表示状態。キャンセルは保存成功ではない|
|M2 BackupFileInput.read|URL throws → Data：64 KiB以下ずつ追加で読む|上限を超えたら失敗、nil／空の読み取りで終端。短い非空readは終端にしない|
|M3 Journal.restore|Data throws → Int：新規件数を返す|Journal actorにシリアライズ。走行中・未対応形式・矛盾は失敗|
|M4 Backup / Entry・JSONDecoder|JSON→format、entries、marks。日時はUnix秒|表示のカメラや外部検索結果は入力スキーマに入らない|
|M5 Database.transaction|throwsする処理→成功またはthrow|BEGIN IMMEDIATE、COMMIT、エラー時ROLLBACK|
|M6 復元クロージャ|D13と既存内容→追加件数|seen集合で同一入力の重複IDも検査。失敗時の部分採択なし|
|M7 Entry.validate()|走行の時系列・品質別件数・区間→throws / Void|開いている走行、時刻範囲外や件数の矛盾は受理しない|
|M8 Database.fetch / save|SQL＋IDまたは型付き値→行／記録結果|Tripの更新でREPLACEせずUPSERTし、サンプルの連鎖削除を避ける|

**他の責務：** MapCoordinatorは背景・検索世代・画面内の地点、LocationRecorderはCore Location delegate、Journalは永続化、Tripは状態遷移、SwiftUIはユーザー操作を所有。OfflineRouting、GuidanceProgress、DeviationMonitor、MopedEligibilityには記録削除や外部ネットワークへの参照がない。

## DB／ファイル仕様

|格納先|キー・レコード構造|アクセス・制限|
|---|---|---|
|trips|id TEXT PRIMARY KEY、body BLOB NOT NULL（TripのJSON）|UUIDで照合・UPSERT|
|samples|seq INTEGER PRIMARY KEY、trip TEXT NOT NULL FK→trips.id、body BLOB NOT NULL（SampleのJSON）|INDEX track(trip,seq)、seq順。親削除時はCASCADE|
|marks|id TEXT PRIMARY KEY、body BLOB NOT NULL（MarkのJSON）|保存・更新。外部の検索候補は変換して紛れ込ませない|
|journal.sqlite|Application Support/MopedMap、上記3表|foreign_keys=ON、secure_delete=ON、busy_timeout=2000ms。OSの通常バックアップから除外。ファイル保護は初回ロック解除後にアクセス可能な方式。DBの独自暗号化とは別|
|viewport.json / mapSettings|中心・表示幅／背景・レイヤー・フィルター|カメラは検証後atomic書込み。記録本体ではない|
|エクスポートJSON|format:Int=1、entries:[{trip,samples}]、marks:[Mark]|32 MiB上限。全体をエンコード後に容量を確認するためピークメモリを保証しない|

参照：[Database.swift](../../Packages/MopedCore/Sources/MopedCore/Database.swift)、[Journal.swift](../../Packages/MopedCore/Sources/MopedCore/Journal.swift)、[起動時の保護設定](../../App/MopedMapApp.swift)。

## プログラム仕様 ALG-RESTORE：同一ID競合時は全体取消

~~~text
関数 restore(D7 復元ファイル: Data) throws -> D14 復元結果の追加件数:Int
  記録中、サイズ超過、decode不可、format != 1 なら失敗
  D13 退避レコード、既存走行・メモ、seen、追加件数を用意
  Database.transaction:
    各走行と測位列について Entry.validate、入力IDの重複を検査
    既存IDなら内容とサンプルを照合：同一は次へ／不一致は例外
    新規は親走行とサンプルを保存し件数を加算
    各地点メモも妥当性、入力ID、既存内容を照合、新規のみ保存
  成功は追加件数、例外はトランザクションを戻して呼出元に伝える
~~~

**実装との対応：** PS-3.2 → SC-RESTORE/M3〜M8 → ALG-RESTORE → 試験T-BK。復元時に同一データを上書きする分岐はない。ローカル変数はseen、追加件数、比較用の旧レコード。非同期のFiles完了と権限変化は入口側のイベントであり、このDB処理中に別の画面モードを直接起動しない。

## 状態モデル：走行

~~~mermaid
stateDiagram-v2
  [*] --> recording: 開始
  recording --> paused: 一時停止
  paused --> recording: 再開 / 新区間
  recording --> finished: 終了
  paused --> finished: 終了
  recording --> interrupted: 権限喪失等・未完了で再起動
  paused --> interrupted: 未完了で再起動
  finished --> [*]
  interrupted --> [*]
~~~

再起動時はDB上の開いた記録を最後の保存時刻でinterruptedにする。アプリが停止していた間の線や距離は補間しない。
