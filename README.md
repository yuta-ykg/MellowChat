# MellowChat

LINE風のシンプルなメッセージ画面を試すためのプロトタイプです。ブラウザで動くWeb版と、SwiftUIで作ったiOS版を含みます。

## Web版

`web/index.html` をブラウザで開くと試せます。トーク一覧・検索・新規トーク、友だち一覧・検索・追加・削除、友だちからトークを始める機能に対応します。会話内容と友だち一覧はブラウザのlocalStorageに保存されます。

## iOS版

1. macOSのXcode 15以降で `MellowChat.xcodeproj` を開きます。
2. `MellowChat` schemeを選び、iOS 17以降のSimulatorまたは接続したiPhoneを選択します。
3. 実機で実行する場合は、XcodeのSigning & CapabilitiesでApple Developerチームを選んでください。
4. ▶︎を押して実行します。

会話一覧、検索、新規トーク、友だち一覧・検索・追加・削除、友だちからのトーク開始に対応し、会話内容と友だち一覧は端末内のUserDefaultsに保存されます。ボトムバーは半透明マテリアル、ぼかし、光沢エッジを使ったLiquid Glass風の見た目です。

## 試作段階の範囲

どちらの版も、メッセージ送受信は同じ端末・ブラウザ内で動くデモです。アカウント登録、友だち招待・承認、端末間のリアルタイム同期、プッシュ通知、画像添付、通話、サーバー接続は含みません。

App Storeで配布する際は、一意のBundle Identifier、アプリアイコン、署名などをXcodeで設定してください。
