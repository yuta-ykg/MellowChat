# MellowChat

LINE風のシンプルなメッセージアプリの試作です。ブラウザで動くWeb版と、SwiftUIで作ったiOS版を含み、両方の友だち・会話・メッセージをSupabaseで同期します。

## できること

- メールアドレスでの登録・ログイン・サインアウト
- 表示名やユーザー名でのプロフィール検索、友だち申請、承認・拒否、友だち削除
- 友だちとの1対1会話の作成、メッセージの送受信
- 友だち・会話・メッセージのクラウド読み書き

各クライアントはWeb版が約4秒、iOS版が約5秒間隔で更新を確認します。Supabase Realtimeにも申請とメッセージのテーブルを登録していますが、クライアント側の画面更新はポーリング方式です。

## Web版

リポジトリのルートでローカルHTTPサーバーを起動し、`http://localhost:8000/web/` を開きます。

```sh
python3 -m http.server 8000
```

未ログイン時は `web/auth.html` の専用ページに移動し、メールアドレスでログインまたは新規登録できます。登録時にメール確認が必要な場合は、確認メールを開いてからログインしてください。

## iOS版

1. macOSのXcode 15以降で `MellowChat.xcodeproj` を開きます。
2. `MellowChat` schemeを選び、iOS 17以降のSimulatorまたは接続したiPhoneを選択します。
3. 実機で実行する場合は、XcodeのSigning & CapabilitiesでApple Developerチームを選びます。
4. ▶︎を押して実行します。

サインイン状態はWeb版ではlocalStorage、iOS版ではKeychainに保存します。ボトムバーは半透明マテリアル、ぼかし、光沢エッジを使ったLiquid Glass風の見た目です。

## Supabase

接続先は東京リージョンのプロジェクト `vxghlwzbmeugozlquffc` です。Web版とiOS版の公開クライアント設定は、各クライアントのソースに設定済みです。別のSupabaseプロジェクトに接続する場合は、`web/index.html`、`web/auth.html`、`MellowChat/RemoteBackend.swift` のURLとpublishable keyを更新してください。

スキーマは次のテーブルを使います: `profiles`、`friend_requests`、`friendships`、`conversations`、`conversation_members`、`messages`。プロフィールはAuth登録時に作成されます。全テーブルでRLSを有効にし、プロフィール検索・申請の送受信・承認/拒否・削除・1対1会話作成は認証済みRPCを通します。会話とメッセージは参加者だけが参照でき、送信者本人による投稿に限定しています。

SQLマイグレーションは次の順に適用します。

1. [`20261222000000_mellowchat_mvp_backend.sql`](supabase/migrations/20261222000000_mellowchat_mvp_backend.sql)
2. [`20261222000001_friend_request_listing.sql`](supabase/migrations/20261222000001_friend_request_listing.sql)

クライアントにはpublishable keyのみを設定してください。`service_role` keyをアプリや公開リポジトリに含めないでください。Authでメール確認が有効な場合、登録後に確認メールのリンクを開いてからログインします。

## 試作段階の範囲

プッシュ通知、画像添付、音声通話、既読状態は未実装です。iOS版はこの作業環境にXcode/Swiftコンパイラがないため、Simulatorでのビルド確認は行っていません。App Storeで配布する際は、一意のBundle Identifier、アプリアイコン、署名などをXcodeで設定してください。
