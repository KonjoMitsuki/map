# 技術選定と設計判断

2026-12-25。費用は参照時点の情報。契約・登録・利用開始の前に再確認する。

## 今回の採用範囲

| 判断 | 理由 | 費用・制約・代替 |
|---|---|---|
| Swift / SwiftUI、iPhone、検証下限iOS 17 | ネイティブUIと位置情報を直接扱える。地図・カメラ操作のSwiftUI APIが使える | iOSビルドにはXcodeが必要。機種確認後に下限を確定する。複雑な操作にはUIKitも使える |
| XcodeプロジェクトとローカルSwift Package | Mac移行後も同じ構成で開ける。SDKに依存しない部分はWSLでも試験できる | 外部のプロジェクト生成ツールは不要。SwiftPMだけではiOSアプリの署名・導入を検証できない |
| [MapKit](https://developer.apple.com/documentation/mapkit) を最初の地図にする | 個別のGoogle請求設定なしでM01を検証できる | ネイティブ地図の従量単価は確認できず。無制限とは扱わない。[Apple規約 Attachment 6](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/#A6) に従い、出典を隠さず、地図データを他社地図へ流用・恒久保存しない。自前の重ね合わせは位置合わせが必要 |
| [Core Location](https://developer.apple.com/documentation/corelocation/cllocationmanager/allowsbackgroundlocationupdates) | 地図に依存せず測位できる。前景で開始し、記録時だけバックグラウンド更新を有効にできる | 追加の外部API契約なし。電池・権限・OS終了の影響がある。[使用中の許可](https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services) で終了後の再起動は期待しない。常時許可や自動開始は別要件 |
| [SQLite](https://www.sqlite.org/transactional.html) | 順次追記と記録状態の変更を同一トランザクションにでき、Linuxでも試験できる | OS同梱ライブラリを使用。モデル変更と移行は自前で管理する。SwiftDataはApple端末に限定してモデル管理を優先する場合の候補 |
| 手動のGitHub Actions、標準 `macos-26` | WindowsからもXcodeで検証でき、意図しない実行を抑えられる | [runner一覧](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md)と[料金表](https://docs.github.com/en/billing/concepts/product-billing/github-actions)を参照。非公開のGitHub Freeは計算量が月12米ドル相当、成果物は500 MB、標準macOSは毎分0.062米ドルの例。他用途と共有する。公開リポジトリの標準runnerは無料。代替はMacでローカル実行 |

## 地図と案内の候補

- [地理院タイル一覧](https://maps.gsi.go.jp/development/ichiran.html) の標準・淡色をリアルタイムに読む場合、出典と一覧へのリンクを表示する。日本周辺のズーム5〜18を対象にする。一括保存や他のタイルへの許可とはみなさない。表示は独自の2D描画か [MapLibre Native](https://github.com/maplibre/maplibre-native/blob/main/LICENSE.md) を検討。後者はBSD系ライセンスの表示条件と依存関係があり、地図配信は別に必要。
- [OSM](https://www.openstreetmap.org/copyright) はODbLの帰属表示・データベースの扱いを確認する。[標準タイルの利用方針](https://operations.osmfoundation.org/policies/tiles/) には識別、キャッシュ、オフライン取得の制限がある。無料の配信基盤とはみなさない。
- 通常経路は [MKDirections](https://developer.apple.com/documentation/mapkit/mkdirections) が候補。案内の規約と提供地域を確認する。原付経路はOSMと [GraphHopper](https://github.com/graphhopper/graphhopper)（Apache-2.0、カスタムモデル）または [Valhalla](https://github.com/valhalla/valhalla)（MIT、動的コスト計算）を比較する。標準の二輪車設定だけで日本の第一種原付に適合するとは限らない。端末の容量・更新負荷とサーバーの運用費が未確定。
- 音声は端末の [AVSpeechSynthesizer](https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer) が候補。外部音声APIを必須にせず、割込み・消音・Bluetooth接続を試験する。音声停止時は視覚案内を残す。
- 手書きは入力時に地理座標へ変換する。画面に固定された画像では縮尺変更に追従できない。[PencilKit](https://developer.apple.com/documentation/pencilkit) を入力に使う場合も保存形式は独立させる。端末内の処理に従量課金サービスは不要。
- バックアップは版付きJSONを優先する。GPXは他アプリとの軌跡交換、GeoJSONは地物交換に適するが、どちらもアプリの全状態をそのまま表せない。座標順・時刻・重複の扱いを形式ごとに定める。

### 今回の試作で選んだ方法

地理院の標準・淡色と白地図には独自の2D描画を使う。白地図で地図サービスを呼び出さずに済み、同じ処理で手書きの座標変換を試験できる。回転・傾斜、ベクトルタイルなどが必要になればMapLibreを比較する。地理院の出典リンクを常時表示し、タイルをアプリの永続データには含めない。

Appleでの施設・住所検索には [MKLocalSearch](https://developer.apple.com/documentation/mapkit/mklocalsearch) を使う。検索語と表示範囲を送るため、明示的に検索したときだけ実行する。UserDefaultsの用途は本人の表示設定に限定し、[Appleの利用理由](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons) `CA92.1` をプライバシーマニフェストに記載した。

## Googleの採用条件

[Maps SDK for iOS](https://developers.google.com/maps/documentation/ios-sdk/usage-and-billing) は請求の有効化と認証が必要。[料金表](https://developers.google.com/maps/billing-and-pricing/pricing) の例では基本のMaps SDKはUnlimited、Compute Routes EssentialsとAutocomplete Requestsは各月10,000件、Text Search Proは月5,000件が無料枠。要求フィールドなどでSKUは変わる。登録・請求設定は未実施。

採用時はアプリとAPIの両方でキーを制限し、サーバー用キーは端末に置かない。検索を間引き、要求フィールドと再試行を絞る。サービス側のクォータと保守的なアプリ側上限を併用し、残量不明・上限到達時には該当APIを停止する。支出を制限できなければ無効のままにする。予算アラート単独では停止できない。

[Routes API](https://developers.google.com/maps/documentation/routes/policies) の経路を地図上に出す場合はGoogleマップに限定する。独自案内への利用可否は未確定。[Navigation SDK for iOS](https://developers.google.com/maps/documentation/navigation/ios-sdk/policies) は商用アプリ限定のため今回の個人利用では採用しない。

## 導入

[AppleのPersonal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/) は無料だがプロファイルの期限は発行から7日。[BariStoreのREADME](https://github.com/barismd/BariStore/blob/2fd0900a4e363a0556179a7af061876d6e8e6f2f/README.md) と[仕組み](https://github.com/barismd/BariStore/blob/2fd0900a4e363a0556179a7af061876d6e8e6f2f/docs/how-it-works.md) では、iOS 27以降でa-Shell系アプリとループバックVPNを使い、端末上でIPAを署名・導入してプロファイルを更新できるとしている。Appleとは別のプロジェクト。本人の端末はiOS 27.4（要確認）で条件を満たす見込みだが、アカウント、実効App ID、署名、バックグラウンド更新と保存データの継続は未検証。Macはないため、当面はこの経路を試す。確認手順は [BUILD_GUIDE.md](BUILD_GUIDE.md) に記載する。

## 2026-12-26 検索地点の目的地指定

M02の目的地指定は経路作成の開始を意味しない。Appleの検索結果由来の目的地はApple地図のメモリ内だけで保持し、バックアップや本人のピンには入れない。

## E04：移動手段は走行後に本人が指定する

新旧の走行記録は自動分類しない。終了または中断した履歴を本人が編集し、端末内と本人の明示的なJSON書き出しにだけ保存する。未分類の記録を原付と表示しない。手段を付け直しても時間・位置・距離の原記録は変えない。地図の累積軌跡では期間と手段の両方を満たす記録を表示し、履歴から直接選んだ1件は優先する。

### N01 入力と経路プロバイダーの分離
外部経路サービス・新規契約はこの変更では有効にしない。経路を準備するときに自前の出発・目的地を外部送信したり、道路の道のりを直線距離で代用したりしない。Appleの検索結果はApple背景に限る。Appleの[MapKitの経路](https://developer.apple.com/documentation/mapkit/mkdirections)は原付規制の確認済み出典ではない。[Apple契約 Location and Maps; User Consents](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/)に記載された位置使用への同意、リアルタイム案内のEULA告知などを、実サービス接続前に本人が確認する。契約への同意、登録、位置情報の送信は行っていない。
