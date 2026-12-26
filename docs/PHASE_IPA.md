# 5つの固定節目版：実機試験用IPA

[生成したCIとビルドログ](https://github.com/KonjoMitsuki/map/actions/runs/51907942427)。5つのチェックアウトを混ぜずにmacOS上でテストし、Release-iphoneos arm64としてビルド。IPAは未署名で、個人の端末へのインストール、実GPS、画面ロック、再署名は未確認。すべてバージョン0.0.0（1）／Bundle ID `org.example.MopedMap`。各版の違いは**ファイル名とソースSHA**で判別する。

|Phase|確認対象|ソースと共通試験|GitHub保存期限（JST）|
|---|---|---|---|
|0|記録開始・中断・再開・保存|[342f95e](https://github.com/KonjoMitsuki/map/commit/342f95e3c1b2743486170dd67adffb38b8222259897afff434c6f25164be4172)、17/17|[12/27 15:59:01](https://github.com/KonjoMitsuki/map/actions/runs/51907942427/artifacts/17898690250)|
|1|背景地図・ピン・描画・表示範囲の復元|[6183f5d](https://github.com/KonjoMitsuki/map/commit/6183f5dc3e21046c1861fad3b5bf41e441f35450a702e96ebff5a46d803ddd33)、22/22|[12/27 16:01:41](https://github.com/KonjoMitsuki/map/actions/runs/51907942427/artifacts/17898461506)|
|2|履歴分類・端末内ファイル書出／復元|[6f200a7](https://github.com/KonjoMitsuki/map/commit/6f200a7bdd8f554c22fcd726eebcee3f6fdf9961aaa16140691b144bb63c142d)、27/27|[12/27 16:03:14](https://github.com/KonjoMitsuki/map/actions/runs/51907942427/artifacts/17898056900)|
|3|出発地・目的地と未確認候補の抑止|[34a2a70](https://github.com/KonjoMitsuki/map/commit/34a2a70dc7b879404332d2a3070e3b23b969162835d54d8fe514cacc70ba6f2d)、40/40|[12/27 16:04:59](https://github.com/KonjoMitsuki/map/actions/runs/51907942427/artifacts/17898950206)|
|4|方向別の規制・本人の回避区間の判定（ナビUI追加前）|[8440bb5](https://github.com/KonjoMitsuki/map/commit/8440bb599e9540880a0a78028205378f466f502ccb34d21f4246446d34ccc35f)、45/45|[12/27 16:06:41](https://github.com/KonjoMitsuki/map/actions/runs/51907942427/artifacts/17898019603)|

|Phase|IPA本体のSHA-256（ZIPのハッシュではない）|
|---|---|
|0|`159222e3fbb703bd6a76d6a1eaae40ab631440e7ec5eb8bc7f2d66cc89115b4c`|
|1|`57c0431438181f2a3dab552a354ef56ea995b50d32232d5da9908c7f36fd15df`|
|2|`b7da749610f61fa19a0d7bdec945a0ebc3886f49a5a8d640b09a53f713b79409`|
|3|`a860e96a29d26d7e432d982589d8040965b05612daf67bb6a2f2b2a17f37ca2b`|
|4|`6072a5038928f753f003a8e00fbdf1c6077fca13be072d8c126f9ceef8b0ea3b`|

**試す前に。** ZIPを展開するとIPA・`SOURCE.txt`・`SHA256SUMS.txt`が入っている。ZIPや未署名IPAのアイコンを直接タップしただけではiPhoneにインストールできない。自身の正規の開発署名と有効なプロビジョニングを使用する。同じ署名・IDで上書きすることを想定し、本番の記録を先に退避。5本の同時インストールを前提にせず、端末・環境が異なる場合のデータ保持は保証しない。古い版に新しいデータを書き戻さず、テストデータのみで試す。秘密鍵・パスワードを共有しない。詳細は[受入確認](PHASE_ACCEPTANCE.md)と[各Phase実装](PHASE_IMPLEMENTATION.md)。

**追加候補版との区別。** 上記のPhase 4は規制判定を加えた最初の節目で、後から追加した[端末内ナビ](LOCAL_NAVIGATION.md)の音声・練習コースUIを含まない。

## Phase 4追加ナビ版の検証結果

対象 [f0ac26c](https://github.com/KonjoMitsuki/map/commit/f0ac26c38150876302a5f428fcbe69ddbdbd07d05b5aa76affdea3c62e0151e1)。[統合CI 51913862862](https://github.com/KonjoMitsuki/map/actions/runs/51913862862) 成功。macOS上の共通テスト53/53（0.424秒）、iPhoneシミュレータUI 9/9（1040.503秒）。新規の架空コース開始→移動→逸脱・再探索→到着→終了は83.622秒。Release iphoneos arm64ビルドも成功。音源が人間に聞こえたこと、実道路パックや現地GPS、本人の端末での署名と動作は、このCIからは確認できない。

[追加版未署名IPAのartifact](https://github.com/KonjoMitsuki/map/actions/runs/51913862862/artifacts/17900800708)（2026-12-27 16:57:29 JSTまで）。ZIPと配布digestは照合一致。IPA 698,588 bytes、SHA-256 `2e5737ac69b4e7ce3313fab08fc8daccfae5d13e718dec778754445a354b4007`。Bundle ID、バージョン、実行ファイルarm64、ZIP整合性を独立に確認した。歴史的なPhase 4節目版とは別のファイル。
