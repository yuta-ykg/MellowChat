# MellowChat

LINE風のシンプルなメッセージ画面を試すプロトタイプです。ブラウザで動くWeb版と、SwiftUIで作ったiOS版を含みます。

## Web版

`web/index.html` をブラウザで開くと試せます。トーク一覧・検索・新規トーク、友だち一覧・検索・追加・削除、友だちからトークを始める機能に対応します。現在のWeb版は会話内容と友だち一覧をブラウザのlocalStorageに保存します。

## iOS版

1. macOSのXcode 15以降で `MellowChat.xcodeproj` を開きます。
2. `MellowChat` schemeを選び、iOS 17以降のSimulatorまたは接続したiPhoneを選択します。
3. 実機で実行する場合は、XcodeのSigning & CapabilitiesでApple Developerチームを選んでください。
4. ▶︎を押して実行します。

会話一覧、検索、新規トーク、友だち一覧・検索・追加・削除、友だちからのトーク開始に対応し、会話内容と友だち一覧は端末内のUserDefaultsに保存されます。ボトムバーは半透明マテリアル、ぼかし、光沢エッジを使ったLiquid Glass風の見た目です。

## Supabaseバックエンド

東京リージョンのSupabaseプロジェクトにMVP用スキーマを適用済みです。テーブルは `profiles`、`friend_requests`、`friendships`、`conversations`、`conversation_members`、`messages`。すべてRLSを有効にし、プロフィールテーブルは本人または友だちだけが参照可能です。認証済みユーザー向けの検索RPCは、ユーザー名・表示名に一致するプロフィール情報だけを最大20件返します。会話・メッセージは参加者だけが参照でき、メッセージ送信も参加者に限定しています。友だち申請/承認・削除・1対1会話作成は認証済みRPCに限定し、メッセージと友だち申請はRealtime publicationに登録しています。

再現用SQLは [`supabase/migrations/20261222000000_mellowchat_mvp_backend.sql`](supabase/migrations/20261222000000_mellowchat_mvp_backend.sql) にあります。`service_role` キーはクライアントやリポジトリに含めないでください。クライアントに設定する場合はpublishable keyのみを使い、RLSを維持してください。

## 試作段階の範囲

Supabaseのデータベース基盤は用意しましたが、Web版・iOS版はまだSupabase AuthやDBに接続していません。両クライアントの友だちと会話は引き続き各端末・ブラウザ内だけのデモです。アカウント登録、友だち招待・承認UI、端末間同期、プッシュ通知、画像添付、通話は今後の実装対象です。

App Storeで配布する際は、一意のBundle Identifier、アプリアイコン、署名などをXcodeで設定してください。
