# ビルド・署名・導入手順

## 1. WindowsとWSL2で共通処理を試す

Ubuntu 24.04で[Swift公式のLinux向け手順](https://www.swift.org/install/linux/)に従い、Swift 6系を用意します。SQLiteの開発ヘッダーと `pkg-config` も必要です。標準のパッケージ管理を使う場合の例です。

```bash
sudo apt install libsqlite3-dev pkg-config
swift --version
swift test --package-path Packages/MopedCore
```

初回検証ではシステムへインストールせず、一時領域にSwift 6.2.3とUbuntuのSQLiteパッケージを展開しました。同じWSL環境で一時ファイルが残っている場合は、リポジトリのルートで次のように再実行できます。

```bash
env PATH="/tmp/opencode/map-toolchain/usr/bin:$PATH" \
  PKG_CONFIG_PATH=/tmp/opencode/map-sqlite/usr/lib/x86_64-linux-gnu/pkgconfig \
  PKG_CONFIG_SYSROOT_DIR=/tmp/opencode/map-sqlite \
  LD_LIBRARY_PATH=/tmp/opencode/map-sqlite/usr/lib/x86_64-linux-gnu \
  swift test --package-path Packages/MopedCore -c release
```

SwiftUI、MapKit、Core Locationを含むアプリのビルドには、macOSとiOS SDKを使います。

## 2. Mac購入前にGitHub Actionsを使う

初回の成功は検証用ブランチの [f7c6f0a](https://github.com/KonjoMitsuki/map/actions/runs/51711038615) です。`main` の初回コミット `7e07075` には座標変換とピンチ操作の修正が含まれません。手動で再ビルドするときは、修正を反映した `main` を使ってください。

1. 接続先は公開リポジトリ [KonjoMitsuki/map](https://github.com/KonjoMitsuki/map) です。既定ブランチは `main`、Gitのオブジェクト形式はSHA-256です。
2. [Actionsの利用量と料金](https://docs.github.com/en/billing/concepts/product-billing/github-actions)を確認します。非公開の場合、標準macOS runnerも計算量の枠を消費します。支払い方法がある場合は、[予算到達時に利用を停止する設定](https://docs.github.com/en/billing/how-tos/set-up-budgets)と残りの枠を確認してください。通知だけでは費用を止められません。
3. `git status --short -uall` で内容を確認します。実データ、署名情報、個人設定を除き、プロジェクト・パッケージ・スクリプト・ワークフロー・文書と原本を既定ブランチへ反映します。`.github/workflows/ios.yml` が既定ブランチ上にあることが手動起動の条件です。
4. [Actions → iOS ビルド](https://github.com/KonjoMitsuki/map/actions/workflows/ios.yml) で「Run workflow」を開き、`main` を選びます。シミュレータ向けの検証だけならIPAのチェックを外します。`macos-26` のXcodeバージョン、共通テスト、シミュレータ向けDebugビルドの結果を順に確認します。`main` へのプッシュでは自動実行しません。
5. 実機向けの検証にはIPAの項目を有効にして実行します。Releaseの `iphoneos` 向けアプリを署名なしでビルドし、プラットフォーム、`location`、arm64、ZIP構造を確認します。成功したら[GitHubにログイン](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts)し、実行結果の「Artifacts」から `MopedMap-unsigned` をダウンロードして外側のZIPを展開します。保存期間は1日、ジョブの上限は20分です。

`MopedMap-unsigned.ipa` は `Payload/MopedMap.app` を収めた未署名の検証用ファイルです。そのままではiPhoneに導入できません。Apple Account、証明書、ペアリング情報をCIに渡す必要はありません。

GitのSSH接続と、Actionsの手動起動に使うGitHubの認証は別です。SSHでプッシュできても、GitHub CLIが未認証の場合はブラウザで実行してください。初回検証に使った `ci/ios-build-7e07075` では、そのブランチへのプッシュに限ってビルドを起動します。

## 3. Macでローカルビルドする

Xcode 26系とiOSシミュレータを用意します。検証用の最低OSはiOS 17です。シミュレータの機種名は固定していません。

```bash
# 共通テストとシミュレータ向けビルド
bash scripts/build-ios.sh

# 同じ検証に実機向けビルドと未署名IPA生成を追加
bash scripts/build-ios.sh --ipa
```

IPAの出力先は `build/MopedMap-unsigned.ipa` です。手動でシミュレータ向けビルドだけを試す場合は次のコマンドを使います。

```bash
xcodebuild -project MopedMap.xcodeproj -scheme MopedMap \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build
```

起動するには `MopedMap.xcodeproj` をXcodeで開き、`MopedMap` スキームとインストール済みのiPhoneシミュレータを選んでRunを実行します。`Debug → Simulate Location` 等で合成の位置情報を使い、追従、拒否、休止、再開を確認します。シミュレータでの成功とロック中の実機記録は別の試験です。

## 4. 個人用iPhoneで署名と更新を検証する

### BariStoreを使う場合（候補、未検証）

開発元の[導入条件](https://github.com/barismd/BariStore#install)と[更新の仕組み](https://github.com/barismd/BariStore/blob/main/docs/how-it-works.md#refreshing)を再確認します。調査時の手順は **iOS 27以降** のa-Shellまたはa-Shell miniとループバックVPNを使う方式です。アプリ本体の最低OSとは別条件です。

1. 対象端末のOSを確認し、開発元の手順、VPN、ペアリング、Apple Accountによる認証と証明書の扱いを確認します。サービス登録、課金、既存証明書の失効などが必要な場合は、その前に相談してください。
2. 利用条件を満たす場合は、開発元の手順で端末側を用意し、「ファイル」から自分でビルドしたIPAを選び、端末上で署名・導入を試します。署名時の実効App IDと利用チームを本人の手元で控えます。
3. まずテスト用メモと短い記録だけを作ります。書き出したJSONをリポジトリ外に退避し、件数、最終測位時刻、表示位置を控えます。
4. 期限前に `Refresh all` を試します。同じ証明書でのプロファイル更新と、別ビルドや再署名による上書き導入を別々に試してください。開発元によれば通常の更新ではアプリ本体のバージョンは変わりません。更新後に起動、件数、位置、権限、ロック中の記録を再確認します。
5. 実効App IDやチームが変わると、既存の保存領域を引き継げない可能性があります。更新に失敗した場合は、元のアプリを消す前にデータの退避と復元可否を確認してください。

### MacとXcodeを使う場合

[Appleのアカウント案内](https://developer.apple.com/help/account/basics/about-your-developer-account/)と[実機実行手順](https://developer.apple.com/documentation/xcode/running-your-app-in-simulator-or-on-a-device)を参照します。

1. 利用可能なApple AccountをXcodeに設定し、iPhoneを接続します。必要に応じて端末側のデベロッパモードを有効にします。
2. アプリターゲットの **Signing & Capabilities** で自動署名と自分のPersonal Teamを選択します。`org.example.MopedMap` は仮の識別子です。初回は一意のBundle IDを設定し、更新時は同じものを使います。Team IDなどの個人設定はコミットしません。
3. Background ModesのLocation updatesと位置情報の用途説明を確認し、実機を実行先にしてRunを実行します。
4. Personal Teamはプロファイルの有効期間が発行から7日、登録できるApp IDが10個、デバイスが3台、1台にインストールできるアプリが3本です。期限前後の再ビルド・再導入とデータの保持を確認します。

実機試験は [TEST_REPORT.md](TEST_REPORT.md) の手順に沿って進めます。端末の位置履歴や個人識別子は試験報告に貼り付けないでください。

## Phase 0の画面操作テスト

使い捨てのmacOS CI上で `bash scripts/build-ios.sh` の後に
`bash scripts/test-phase0-simulator.sh` を実行する。iPhoneシミュレータ1台を起動し、
位置情報許可と合成位置だけを設定して、記録開始→一時停止→再開→保存→再起動、
記録中の強制終了からの中断表示、白地図選択の再起動後の復元をUIで確認する。
個人端末・実座標・署名・外部テストサービスは使わない。
この試験だけで実機のロック中受信や署名更新後の保持が確認できたとはしない。

Phase 1は同じシミュレータで、マーカーの保存・別背景・再起動後の再編集と、手で地図を動かした前後のピン位置の再現（画面座標4pt以内）も確認する。開発ブランチで完全な画面試験とIPA生成を行うコード変更コミットには `[phase-check]` を付ける。通常のコード変更は共通テスト＋iOSビルドのみ。
