# alamode_app — Claude向けプロジェクト情報

## 技術スタック
- Flutter (Web, Chrome) — 起動は常に `flutter clean && flutter pub get && flutter run -d chrome`
- Supabase (バックエンド・DB)
- SharedPreferences (ローカルストレージ)
- フォント: PinyonScript, PlayfairDisplay, Corinthia（いずれも英字専用の装飾フォント）、NotoSerifJP（和文、本文・見出し・AppBarタイトルすべて）。当初は参考サイト https://033.audio/ja に合わせて本文=Noto Sans JP／見出し=Noto Serif JPの2書体構成にしていたが、「全部明朝系がいい」との要望でNoto Serif JPに一本化し、NotoSansJPは`pubspec.yaml`・アセットとも削除した。可変フォント（1ファイルでweight軸を持つ）のため、`pubspec.yaml`では`weight:`指定なしで1行だけ登録すればよい
- **配布形態は現状Webサイト（GitHub Pages）のみ**。Android/iOSのネイティブアプリ化を進行中（詳細は末尾「iOS/Androidアプリ化」を参照）。

## Gitブランチ
- `main`に直接pushしてよい（公開中のアプリではないため、一時的にビルドが壊れても問題ない）
- `main`へのpushで`.github/workflows/deploy.yml`が自動実行されGitHub Pagesにデプロイされる点は認識しておくこと

## Supabaseテーブル構造

### `user` テーブル
| カラム名 | 内容 |
|---|---|
| `user_id` | ユーザーID (PK) |
| `user_name` | ユーザー名 |
| `user_birthday` | 生年月日 |
| `user_gender` | 性別 |
| `user_createdate` | データ作成日時 |
| `user_update` | データ更新日時 |

### `item` テーブル（確度の高い商品情報）
| カラム名 | 内容 |
|---|---|
| `item_id` | 商品ID (PK) ※`id`ではない |
| `brand_id` | ブランドID (FK→brand) ※`item_brandid`ではない |
| `item_name` | 商品名 |
| `item_category` | カテゴリー ※`brand_genre`ではない |
| `item_price` | 価格（税込） |
| `item_roomtemperature` | 常温可 (yes/no) |
| `item_individualwrapping` | 個包装可 (yes/no) |
| `item_expirydate` | 賞味期限（日数）|
| `item_online` | オンライン購入可 (yes/no) |
| `item_URL` | 商品URL ※DBでは`item_url`(小文字)で返ってくる |
| `item_imageurl1` | 画像URL1 |
| `item_imageurl2` | 画像URL2 |
| `item_imageurl3` | 画像URL3 |
| `item_description` | 商品説明 |
| `item_createdate` | データ作成日時 |
| `item_update` | データ更新日時 |

### `brand` テーブル
| カラム名 | 内容 |
|---|---|
| `brand_id` | ブランドID (PK) ※`id`ではない |
| `brand_name` | ブランド名 |
| `brand_company` | 会社名 |
| `brand_createdate` | データ作成日時 |
| `brand_update` | データ更新日時 |

**注意**: brandテーブルに`brand_genre`は存在しない。ジャンルはitemテーブルの`item_category`を使う。

### `useritem` テーブル（ユーザーが入力した商品情報）
| カラム名 | 内容 |
|---|---|
| `useritem_id` | ユーザー商品ID (PK) |
| `user_id` | ユーザーID (FK→user) |
| `useritem_name` | ユーザー商品名 |
| `useritem_brand` | ユーザーブランド |
| `useritem_company` | ユーザー会社名 |
| `useritem_category` | ユーザーカテゴリー |
| `useritem_price` | 価格（税込） |
| `useritem_roomtemperature` | 常温可 (yes/no) |
| `useritem_individualwrapping` | 個包装可 (yes/no) |
| `useritem_expirydate` | 賞味期限（日数）|
| `useritem_online` | オンライン購入可 (yes/no) |
| `useritem_memo` | 商品メモ |
| `useritem_URL` | 商品URL |
| `useritem_image` / `useritem_image2` / `useritem_image3` | ユーザー写真（最大3枚、`0009_useritem_multi_image_and_public_toggle.sql`で2・3枚目追加）。ログイン中に投稿したものはSupabase Storage（`useritem-images`バケット、`0008_useritem_image_storage.sql`）の公開URL(https)。未ログイン(ゲスト)時はブラウザSharedPreferences内のローカルキー文字列（他端末からは見えない） |
| `useritem_public` | この投稿を他ユーザーにも公開するか (boolean, デフォルトtrue)。`0009_useritem_multi_image_and_public_toggle.sql`で追加。Memoの登録・編集画面でユーザーが投稿(イベント)単位で切り替え可能 |
| `item_id` | 商品ID (FK→item, nullable) |
| `useritem_createdate` | データ作成日時 |
| `useritem_update` | データ更新日時 |

### `event` テーブル（贈った/もらった記録）
| カラム名 | 内容 |
|---|---|
| `event_id` | イベントID (PK) |
| `user_id` | ユーザーID (FK→user) |
| `useritem_id` | ユーザー商品ID (FK→useritem) |
| `event_how` | present=贈った / treat=もらった |
| `event_reaction_rating` | 相手の反応（★1〜5）|
| `event_taste_rating` | 自己評価（★1〜5）|
| `event_memo` | メモ |
| `who_id` | 相手 (FK→who) |
| `event_date` | イベント日付 |
| `event_createdate` | データ作成日時 |
| `event_update` | データ更新日時 |

### `who` テーブル（人物）
| カラム名 | 内容 |
|---|---|
| `who_id` | 人物ID (PK) |
| `user_id` | ユーザーID (FK→who) |
| `who_name` | 人物名 |
| `who_birthday` | 生年月日 |
| `who_gender` | 性別 |
| `who_createdate` | データ作成日時 |
| `who_update` | データ更新日時 |

### `favorite` テーブル（お気に入り）
| カラム名 | 内容 |
|---|---|
| `favorite_id` | お気に入りID (PK) |
| `user_id` | ユーザーID (FK→user) |
| `item_id` | 商品ID (FK→item) |
| `favorite_createdate` | データ作成日時 |
| `favorite_update` | データ更新日時 |

### `inquiry` テーブル（お問い合わせ、`0007_inquiry_table.sql`）
| カラム名 | 内容 |
|---|---|
| `inquiry_id` | お問い合わせID (PK) |
| `user_id` | ユーザーID (FK→auth.users, nullable。未ログインでも送信可) |
| `inquiry_type` | `error_report` / `bug_report` / `other` / `business` / `account_deletion` / `photo_report`（他ユーザー投稿写真の通報、`0008_useritem_image_storage.sql`で追加） |
| `inquiry_name` | お名前（error_report/bug_reportはnull）|
| `inquiry_email` | メールアドレス（error_report/bug_reportはnull）|
| `inquiry_company` | 会社名（businessのみ）|
| `inquiry_content` | お問い合わせ内容 |
| `inquiry_createdate` | データ作成日時 |

**重要**: insertのみ許可（`with check (true)`）、selectポリシーは一切無い。送信者自身を含めクライアントからは読み返せない設計にしている（お問い合わせ内容が他ユーザーへ漏れる経路自体を無くすため）。管理者はSupabaseダッシュボード（サービスロール）から直接確認する。

## ローカルストレージ (SharedPreferences) のキー
※現在の実装はSupabaseのfavoriteテーブルを使わずSharedPreferencesで管理している（暫定）

| キー | 型 | 内容 |
|---|---|---|
| `favorite` | StringList | お気に入りitem_idの一覧 |
| `present_list` | StringList | Memoタブの記録（JSONエンコード）|
| `memo_show_sent` | bool | Memoタブの最後のタブ状態（贈った/貰った）|
| `pending_sync_presents` | StringList | ログイン中ユーザーがオフライン等でSupabase保存・更新・削除に失敗した際の再送信待ちキュー（JSONエンコード、`_op`が`create`/`update`/`delete`）。保存・更新・削除・一覧取得のたびに自動フラッシュされる |
| `presents_cache_$uid` | String(JSON) | ログイン中ユーザーの最後に取得成功したMemo一覧のキャッシュ（オフライン時のフォールバック表示用）|
| `home_items_cache` / `home_items_cache_fetched_at` | String(JSON) / int(ms) | Homeの商品一覧の最後に取得成功した結果とその取得時刻（オフライン時のフォールバック表示用）|
| `favorite_items_cache` | String(JSON) | お気に入り登録商品の最後に取得成功した商品データのキャッシュ（オフライン時のフォールバック表示用）|

## ファイル構成
```
lib/
  main.dart         # AppColors, テーマ, MainApp(フッター), buildStarRating, AdUtils
  view/
    home.dart       # Searchタブ, ItemCard, ItemDetailScreen, HomeFilterDialog
    favorite.dart   # Favタブ
    memo.dart       # Memoタブ（旧present.dart）
    user.dart       # Settingタブ
    person_management.dart  # 人物管理画面（who一覧・リネーム・統合・削除。Setting内と
                             # Memoの「贈った相手」欄のアイコンボタン、両方から遷移）
    person_detail.dart      # 人物詳細画面（人物管理の一覧から人物をタップで遷移。
                             # その人との記録一覧・統計・誕生日編集）
  services/
    person_service.dart     # 人物管理・人物詳細画面のSupabase操作（who/eventのCRUD・
                             # 統合・誕生日リマインダー計算）
  widgets/
    header.dart     # ヘッダー（PinyonScriptで "a la mode"）
    lace_band.dart  # Home/Memo/Favorite/Settingの見出し上部に表示する装飾レース帯
    person_icon.dart        # PersonIconService(アイコンのローカル保存)・PersonAvatar・
                             # PersonIconPickerDialog
```

## レース帯（LaceBand、`lib/widgets/lace_band.dart`）
- Home/Memo/Favorite/Settingの各タブのAppBar上部に表示する装飾画像帯。`assets/images/lace.webp`は単色（黒）の線画で、`LaceBand`が`ColorFiltered`（`ColorFilter.mode(テーマ色.withValues(alpha: 0.9), BlendMode.srcIn)`）で現在のテーマカラーに着色して表示する（テーマ変更に追従させるため。着色しないと黒のまま出る）。
- **着色が薄すぎて柄が判読できない不具合（2026-12-19）**: `ColorFilter.mode(color, BlendMode.srcIn)`の濃さは、フィルター側の`alpha`だけでなく元画像のアルファチャンネル（線のカバレッジ）にも左右される（`srcIn`は出力アルファ=フィルターalpha×元画像alphaのため）。今回の線画は細い線を1456×800→349×192へLanczos法で縮小した際に線が平均化され、アルファ値が中央値28/255・最大183/255程度まで大きく希釈されていた。そのため`ColorFiltered`側のalphaを0.55→0.9に上げただけでは実際の見た目はほぼ変わらず、画像のアルファチャンネル自体を保存時に`np.clip(alpha*4, 0, 255)`でブースト（線の芯の部分が255近くまで回復し、輪郭の自然なアンチエイリアスは保持）してはじめて、はっきり判読できる濃さになった。**この画像を差し替える際は、縮小後のアルファ値がどの程度希釈されているか確認し、必要なら同様にブーストしてから保存すること**（単にColorFilteredのalphaを上げるだけでは解決しない）。
- 元データは1456×800pxのオーナメント調モチーフ（アーチ状の柄1つが画像の端から端まで隙間なく収まっており、横に繰り返しても柄がつながるように作られている）だが、そのままFlutterの`Image.asset`に表示高さ(64px)まで実行時に縮小させると、Skiaの縮小処理で細い線が点々に潰れて判読不能になる（12倍以上の縮小のため）。そのため`assets/images/lace.webp`自体をPillowで事前に高品質リサイズ（表示高さの3倍=192px、Lanczos法）してから保存しており、実行時の縮小倍率を小さく抑えることで線の判読性を確保している。**この画像を差し替える際は、必ず元データを表示高さの2〜3倍程度に事前縮小してからwebp化すること**（実行時縮小に任せると同じ問題が再発する）。
- `LaceBand(height: ...)`はアーチ状の柄1つが画像の端から端まで隙間なく収まっている（左右の縁・下端の一本線が画像の境界ぴったりに達している）ことを利用し、`DecorationImage(repeat: ImageRepeat.repeatX, fit: BoxFit.fitHeight)`で横一面に柄をループ表示する（縦横比は維持し、引き伸ばさない）。デフォルト・全呼び出し箇所とも`height: 48`（線画だった時期は24〜40pxだと細部が潰れたため一時64pxまで上げたが、塗りつぶし柄に差し替えた後は縮小耐性が上がったため、「もう少し小さくても良いかも」という指摘を受けて48pxに戻した）。
- Home/Memo/Favorite/Settingの各AppBarは、レース帯と見出しの間の余白を確保するため、AppBarの`title:`/`actions:`（全体を`toolbarHeight`の中央に配置してしまい、帯と見出しの間隔を個別指定できない）を使わず、`flexibleSpace`内に`Column([LaceBand(height: ...), SizedBox(height: ...), Expanded(見出し行)])`を直接組み、`toolbarHeight`をレース高さ+間隔+見出し行の高さの合計に設定している（Home: 76.0=40+4+32、Memo/Favorite/Setting: 68.0=40+4+24）。見出しの`Text`はAppBarの`title`スロットを経由しないため、スタイルは`Theme.of(context).appBarTheme.titleTextStyle?.copyWith(...)`を明示的に指定する必要がある（同様にアクションの`IconButton`も`color: AppColors.blackDark`を明示）。
  - 間隔(レース↔見出し)とExpandedの見出し行の高さ・レース自体の高さは、ユーザーからの指摘のたびに数値を調整してきた経緯がある: 当初28px+40px+レース64px → 「上下余白が広すぎる」で28px+20px+レース48px → 「レースの下がまだ広く空いてる、見出しの文字が切れないように、下ももっと詰めて」で10px+24px+レース48px（2026-12-19）→ 「メイン画面が下すぎてヘッダーをもっと小さくまとめたい」で6px+24px+レース40pxに縮小 → 日付バナーをレースに統合した際にさらに4px+24px+レース40pxまで詰めた（2026-12-22）。見出し行を減らしすぎると文字(特にCJKフォントの行送り)が上下に切れるリスクがあるため、高さを削るときは必ずビルド後にスクリーンショットでテキストの上端・下端が描画領域内に収まっているか確認すること(目安: fontSize 18のNotoSerifJPなら実測で18px前後のインク高さ+上下数px程度の余裕が必要)。
- **日付イベントバナーをレース帯に統合（2026-12-22、「日付をレースの上に移動して。文字の下に薄い背景付けられる？それでヘッダーを全体的に上に詰めて」との指摘）**: 従来は`Header`(ロゴ)と各画面のAppBar(レース帯)の間に`DateEventBanner`という独立した行(高さ16px)を挟んでいたが、これを廃止し、`LaceBand`自体が`Stack`で日付テキストを中央に重ねて表示するよう統合した(`lib/widgets/date_event_banner.dart`は削除、ロジックは`lib/widgets/lace_band.dart`に移設)。
  - レースの着色(`ColorFiltered`)は帯画像のみに適用し、日付テキストとその背景は`Stack`の別レイヤーに置くことで着色の影響を受けないようにしている。背景は柄の上でも文字が読めるよう、白・alpha 0.78の半透明ピル(`BorderRadius.circular(999)`)にした(「文字の下に薄い背景」の指摘への対応)。
  - `LaceBand`はHome/Memo/Favorite/Settingの4画面がそれぞれ個別に呼び出すため(MainApp側から日付データをpropsで渡す経路が無い)、日付イベント一覧は`main.dart`の`dateEventsNotifier`(`ValueNotifier<List<DateEvent>>`、`themeNotifier`等と同じグローバル共有の仕組み)経由で共有している。表示オン/オフは既存の`dateEventBannerEnabledNotifier`をそのまま流用。複数件ある場合の25秒ごとのフェード切り替え・`disableAnimations`時の固定表示ロジックも`LaceBand`内に移設して維持した。
  - この統合により`DateEventBanner`用の独立行(16px)が無くなった分、ヘッダー全体の高さがさらに縮んだ。あわせてレース↔見出しの間隔も6→4pxへ再度詰めている。
  - 副作用として、タブ切り替えで`LaceBand`が再生成されるたびに日付の自動切り替えインデックスが0にリセットされるようになった(以前はMainApp側で状態を1つだけ保持していたため切り替わらなかった)。表示上ほぼ気づかれない差のため許容している。
  - 同時に「贈った貰ったタブがもっと上にいけるはず」との指摘で、Memoの`_buildTypeToggle()`(贈った/貰ったの切り替えボタン行)の上余白(`margin`)も12→4pxに詰めた。**ただしこれは上だけを詰めてほしいという意図で、下まで4pxに揃えてしまったのは誤りだった**(「下詰まりすぎだから下は戻して」との指摘)。`margin: EdgeInsets.fromLTRB(16, 4, 16, 12)`に修正し、見出し↔トグルは詰めたまま、トグル↔本文の間は元の広さ(12px)に戻した。
  - さらに「選択中線が文字に近すぎる」との指摘で、`CommonWidgets._buildToggleOption`(`lib/view/memo.dart`)の選択中下線を描く`AnimatedContainer`に`padding: EdgeInsets.only(bottom: 8)`を追加した。この下線はアイコン+文字の`Row`に直接くっつく形で`BoxDecoration.border.bottom`として描かれており、`Row`とContainer間に余白が無かったため文字に密着して見えていた。
- **Settingページでスクロールすると見出しに本文が被って見える件（2026-12-22）**: 4画面共通のAppBar(LaceBand+見出し)は`scrolledUnderElevation: 0`(グローバルテーマ由来)のため、スクロールしてもヘッダーとの境目が全く示されず、固定された「設定」見出しの直下までカードが迫って見えた。対応として、Home/Memo/Favorite/Settingの各AppBarに`scrolledUnderElevation: 3`・`shadowColor: AppColors.shadowColor`を個別指定し、本体がスクロールされた時だけヘッダー下に影が出るようにした(未スクロール時は`elevation: 0`のまま平ら)。見出し直下の余白は28→40pxまで一度広げすぎたが、「`お菓子を贈った人・貰った人一覧`のトップと同じぐらいの余白のイメージ」との指摘で、カード自身の内側上余白(20px)に合わせて`all(20)`に戻した(結局、本来の値のまま。見出しとカードの間、カードの内側上端の余白が同じ20pxで揃い、リズムが合う見た目になる)。
  - **それでも「まだ小さすぎる」との指摘（2026-12-22）**: 固定ヘッダー+スクロール本体という構成では、どんなパディング設定でも「本文の途中(カードの内側や行と行の間)がちょうどヘッダーの下端に重なる」瞬間が原理的に必ず発生する(スクロール量に応じて連続的に間隔がゼロへ近づくため)。これを完全に無くすには常時固定の白フェード等が必要だが、`Stack`+`LinearGradient(white→transparent)`のオーバーレイを試したところ、スクロール中の影(`scrolledUnderElevation`)と重なって濁ったグレーの帯に見えてしまい逆に見栄えが悪化したため**不採用**。代わりに次の2点で「最悪値を底上げ」する方針にした: ①`scrolledUnderElevation`を3→6・`shadowColor`を専用の`AppColors.headerScrollShadowColor`(`0x40000000`、カードの影`shadowColor`より濃い)に変更し境目をより分かりやすくする、②各カード間の`SizedBox`を16→24px、`_buildNotificationSection()`のカード内側`padding`を`vertical: 8`→`16`、3つの`SwitchListTile`の`contentPadding`を`EdgeInsets.zero`→`symmetric(vertical: 6)`にして、カードの先頭や行の継ぎ目がヘッダー直下に来た場合でも極端に詰まって見えないようにした。複数のスクロール位置(150/300/450/600/800/1000px)でスクリーンショット確認済み。
  - Home画面は横スクロールの`PageView`の中に各ジャンルの縦スクロールリストが入れ子になっている構造のため、`scrolledUnderElevation`が内側の縦スクロールを検知できるかは未検証(検知できなくても単に影が出ないだけで実害は無い)。Memo/Favorite/Settingは本文が直接`SingleChildScrollView`/`ListView`のため問題なく動作することを確認済み。
- **2026-12-19のレース画像第3版**: ユーザーが改めて承認した1456×880pxの画像（黒塗りの壺・花モチーフにドロップシャドウ付き、線画ではなく塗りの柄）に差し替えた。今回は塗りが多く縮小してもアルファ値の中央値が200前後残るため、特別なアルファブーストは不要だった（念のため同じくPillowで表示高さの3倍=192pxに事前リサイズしてから保存）。ドロップシャドウ部分もColorFilteredで着色されるが、本体より低いアルファのまま着色されるため、テーマカラーの柔らかい縁取りのように見えて違和感はない。
- **塗りつぶし柄に変えたら色が濃すぎた件（2026-12-19）**: 線画だった旧アセットは縮小でアルファが希釈されるため`alpha: 0.9`まで上げる必要があったが、塗りつぶしの新アセットはほぼ不透明なため、同じ0.9だと黒に近いほど濃く出てしまっていた。塗りつぶし柄では`alpha: 0.6`程度でも十分はっきり判読できるため、淡いテーマカラーの装飾に戻した。**この画像を今後また線画系に戻す場合はalphaを上げ直す必要がある**(塗りか線画かでちょうど良いalphaが変わる)。
- **表示高さも64→48pxに縮小（2026-12-19、「もう少し小さくても良いかも」という指摘を反映）**。塗りつぶし柄は線画より縮小耐性が高いため48pxでも柄がはっきり判読できる。さらに2026-12-22、「ヘッダーをもっと小さくまとめたい」との指摘で48→40pxまで再縮小（`LaceBand`のデフォルト値も合わせて変更）。
- **ヘッダー直下にグレーのグラデーションが入る不具合（2026-12-19）**: 日付イベント帯の背景を白にしても、その上部にうっすらグレーのグラデーションが残って見える不具合があった。原因は`ResponsiveWidthBox`（`lib/widgets/responsive_width.dart`）が本体コンテンツを“白いカード”に見せるため`DecoratedBox`に`boxShadow: [BoxShadow(blurRadius: 16)]`を付けていたこと。`BoxShadow`のぼかしはカードの上端からも上ににじむため、ヘッダー直下にあるこのグレーの影が透けて見えていた。**`boxShadow`は削除し、`ColoredBox(color: Colors.white)`のみにした**（影で“浮かせる”演出より、ヘッダー・日付帯・レース帯と地続きの白を優先）。影を使った装飾を今後追加する場合は、上方向ににじまないよう`offset.dy >= blurRadius`にする等の配慮が必要。
- **ロゴとの余白が気になる、との指摘（2026-12-19）**: `Header`（`lib/widgets/header.dart`）の`toolbarHeight`を52→46、ロゴの`Padding`を`symmetric(vertical: 6)`→`only(top: 10, bottom: 2)`の非対称に変更（上端クリアランス8px以上は維持しつつ下側の余白だけ詰める）。あわせて`DateEventBanner`の高さも20→18に詰めた。
- **「メイン画面が下すぎてヘッダーをもっと小さくまとめたい」との指摘（2026-12-22）**: ヘッダー全体（ロゴ帯・日付帯・レース帯・見出し）を一段階ずつさらに縮小。`Header`の`toolbarHeight`を46→42、ロゴPaddingを`top:10,bottom:2`→`top:8,bottom:1`（上端クリアランス8pxは維持）、`DateEventBanner`の高さを18→16、レース帯を48→40px、レース↔見出しの間隔(SizedBox)を10→6pxに変更。見出し行自体の高さ(Expandedスロット、24px)は文字切れ再発防止のため据え置いた。結果、各タブの`toolbarHeight`はHome: 90.0→78.0、Memo/Favorite/Setting: 82.0→70.0に。ビルド後にスクリーンショット＋ピクセルサンプリングで見出しテキストに上下の欠けが無いことを確認済み。

## 商品カード(Search/Fav)の2列グリッド化（2026-12-23）
- `lib/view/home.dart`の`ItemCard`/`ItemCardSkeleton`を全面的に書き換え、Search(home.dart)・Favorite(favorite.dart)の商品一覧を1列の横長カードから2列グリッドに変更した。列数は常に2列固定（スマホ375pxでも2列）。
- 列数・余白・列間は共通関数`buildTwoColumnCardGrid(List<Widget Function(bool isDesktop)> cardBuilders)`（home.dart、`ItemCard`クラスの直前）に集約した。内部で`LayoutBuilder`によりその時点の利用可能幅(`ResponsiveWidthBox`で最大760pxに制限済み)を見て、600px以上なら「デスクトップ」扱い(左右余白なし・列間16px)、未満なら「スマホ」扱い(左右余白20px・列間12px)に切り替える。行間はどちらも20px。呼び出し側は商品データごとに`(isDesktop) => ItemCard(...)`という関数のリストを渡すだけでよい。
- 画像のアスペクト比もこのisDesktopで切り替える（デスクトップ3:2・スマホ4:3）。`CardImageBand`（`lib/widgets/card_image_band.dart`）はこれまで幅から高さを決め打ちのクランプ式(`heightForWidth`)で計算していたが、呼び出し側が任意の`aspectRatio`(幅/高さ)を指定できるよう変更した。Memo(`memo.dart`)側は従来通り1列のままだが、こちらも新しいapiに合わせて「画像高さ=カラム内幅×0.38」(`aspectRatio: 1/0.38`)を明示的に渡すよう変更している。
- カード自体の枠線・影は廃止し、区切りはグリッドの余白のみにした。商品名・価格の文字色もテーマ色(青系)から墨色(`AppColors.blackDark`)に変更（ブランド名のみテーマ色の70%不透明度を残している）。
- ハートボタン（`FavoriteButton`）に`size`/`tapTargetSize`/`circleDiameter`の3パラメータを追加し、画像右上に重ねて表示できるようにした。見た目は32px白円(不透明度90%)+18pxハートだが、`IconButton`の`constraints`を`tapTargetSize`(44px)で広げることでタップ領域だけを大きくしている（`circleDiameter`を指定した時だけ、アイコンを白円で包むdecorationが付く。他の呼び出し箇所(商品詳細画面)は`size`のみ指定したままで従来通りの見た目・挙動を維持）。
- スケルトン(`ItemCardSkeleton`)も同じ`buildTwoColumnCardGrid`を使った2列グリッドに書き換え、画像部分のアスペクト比・テキスト部分の行数を実カードと完全に揃えてレイアウトシフトが起きないようにした（Playwrightで読み込み中→読み込み後のスクリーンショットを比較し、カード位置が1pxもずれないことを確認済み）。
- 広告(`AdUtils`、現状Webでは常に無効)が有効な場合だけ、2列グリッドとの組み合わせを作り込むコストに見合わないため、従来通りの1列+広告差し込みリストにフォールバックするようにした（`AdUtils.adsEnabled`の分岐）。

## トースト(SnackBar)の挙動（2026-12-23）
- 削除・お気に入り解除のUndoトースト（`memo.dart`の`_queuePendingDelete`、`favorite.dart`の`_queuePendingRemove`）が「4秒で自動的に消えるはずが、実際には表示されたまま二度と消えない」不具合があった。Playwrightで条件を1つずつ切り分けた結果、**このFlutterビルド(3.44.6)では`SnackBarAction`を付けたSnackBarだけ`duration`による自動消去タイマーが機能しない**ことを確認した（action無しの単純なSnackBarは正しく4秒で消える。`clearSnackBars()`/`hideCurrentSnackBar()`を直前に呼ぶかどうかは無関係で、原因はactionの有無のみ）。
  - 対応として、Flutter組み込みの自動消去に頼るのをやめ、既存の`Future.delayed(undoWindow, ...)`（実削除を確定するタイマー、Undo可能な猶予期間として元々4秒で実装済み）の中で明示的に`messenger.hideCurrentSnackBar()`を呼んで強制的に閉じるようにした。これにより「元に戻す」ボタンは引き続き機能しつつ、4秒で確実に消えるようになった。
  - 同じ原因不明のFlutter側の挙動に今後また遭遇した場合に備え、`SnackBarAction`付きのSnackBarを新設する際は自動消去を信用せず、同様に明示的なタイマーで閉じる設計にすること。
- トースト表示前に前のトーストを即時消去する処理は、全箇所`messenger.clearSnackBars()`ではなく`messenger.hideCurrentSnackBar()`に統一した（`clearSnackBars()`は本来「表示中+待機中の全件」をまとめて消す用途で、`main.dart`の画面遷移時クリア（`_HistoryObserver`）のように単独で呼ぶ分には問題ないが、`showSnackBar()`の直前で呼ぶパターンは上記のaction問題とは別に紛らわしいため避けた）。共通ヘルパー`memo.dart`の`Utils.showSnackBar(context, message, {duration})`に`duration`引数を追加し、memo.dart内の素朴な`ScaffoldMessenger.of(context).showSnackBar(...)`呼び出しは全てこちらに統一した。`main.dart`の全画面共通ヘルパー`AppSnackBar.success`/`.error`も同様に修正済み。
- トーストの表示位置は、Memoタブの+ボタン(FloatingActionButton、既定で下端から16px・高さ56px)に重ならないよう、`main.dart`の`_snackBarTheme`の`insetPadding`を`EdgeInsets.fromLTRB(16,12,16,88)`に変更した（下側だけ88px確保し、+ボタンの上端(画面下端から72px)より16px以上上に浮くようにしている）。FABが無い画面でもトーストが下部ナビのすぐ上に収まるだけで害はない。

## 保存前の重複警告ロジック修正（2026-12-23）
- Memoの保存前フォーム内バナー(`memo.dart`の`_computeDuplicateWarnings`、「贈った」記録のみ対象)は、以前は相手名・商品名・ブランド名を単純な`.trim()`の完全一致で比較していたため、名前検索ダイアログ経由で選んだ表記と手入力の表記が全角/半角・ひらがな/カタカナ・区切り記号・空白などでわずかに異なるだけで一致判定を取りこぼし、警告が出ないことがあった。既存の正規化関数`Utils.normalizeString`（ひらがな→カタカナ変換・小文字化・区切り記号や空白の除去。元々はブランド名表記ゆれ統合機能で使用）を相手名・商品名・ブランド名すべての比較に使うよう変更し、表記ゆれに強くした。
- あわせて、仕様で明示された「1年以内」の条件が未実装だった（以前はどれだけ古い記録でも対象になっていた）ため、`DateTime.now().difference(date) > Duration(days: 365)`の記録は重複候補から除外するようにした。Playwrightで「同名・同ブランド・同じ相手」かつ日付が1年以内の場合は警告バナーが出て、1年より古い場合は出ないことを確認済み。

## サブ画面の操作要素位置（2026-12-23）
- `ResponsiveWidthBox`は`body`だけを最大760pxのカラムに収めるため、Scaffoldの`AppBar`自体(戻る矢印・ゴミ箱アイコン等)は従来通り画面全幅に表示されていた。そのためデスクトップ等の広い画面では、戻る矢印・ゴミ箱アイコンがカラムの外側、画面の物理的な端に表示されてしまっていた。
- `lib/widgets/responsive_width.dart`に`double responsiveSidePadding(BuildContext context, {double maxWidth = 760})`を追加し（`(画面幅-760)/2`をクランプ）、サブ画面(戻る矢印を持つ画面)のAppBarの`leading`にこのパディングを足して内側に寄せるようにした。対象: `memo.dart`(記録フォームの戻る矢印・ゴミ箱)、`auth.dart`、`legal.dart`(利用規約・プライバシーポリシー)、`person_management.dart`、`person_detail.dart`、`person_karte_edit_screen.dart`、`home.dart`(商品詳細画面)、`user.dart`(マイページ・アプリについて・`_buildInfoScreen`共通ヘルパー等)。Home/Memo/Favorite/Settingの4つのメインタブ自身のAppBar(LaceBand使用)は対象外（戻る矢印が無いため）。
- `person_management.dart`・`person_detail.dart`・`person_karte_edit_screen.dart`・`user.dart`の一部画面は元々`body`が`ResponsiveWidthBox`で囲われておらず、デスクトップでは本文も画面全幅に広がっていたため、あわせて`ResponsiveWidthBox`で囲んだ（「アプリについて」画面はセンター寄せの演出済み画面のためAppBarのみ修正し、本文は据え置き）。
- ログイン画面(`auth.dart`)の`TabBar`（ログイン/新規登録）もAppBarの`bottom:`に直接置くと画面全幅に広がっていたため、`PreferredSize`+`Center`+`ConstrainedBox(maxWidth:760)`で包み、カラム幅に揃えた。

## その他の細かい修正(2026-12-23)
- **名前検索ダイアログ**(`ItemSearchDialog`、`lib/view/memo.dart`): 「お菓子の名前」「ブランド・会社名」欄の検索アイコンから開くと、検索欄が毎回空の状態で開いていた。名称欄に既に入力済みの文字列がある場合は`initialQuery`として渡し、ダイアログの検索欄に引き継いだ上で自動的に検索を実行するようにした(`_showSearchDialog`で現在の欄のテキストを読み取って渡す)。検索結果のサムネイルは元々`item_imageurl1`があれば実画像(`Image.network`、失敗時はプレースホルダーアイコンへのフォールバック付き)を表示する実装が既にあったため変更不要だった。
- **メモ欄の残り文字数**: 入力ごとの更新自体は`_controllers['present_memo']`にリスナー(`_updateRemainingChars`)が既に付いておりライブ更新されていたが、既存記録を編集で開いた際の初期表示が常に「残り200文字」固定のままになっていた(`_remainingChars`が`_initializeForm()`でメモ本文の既存文字数を元に再計算されていなかったため)。`_initializeForm()`末尾で`_remainingChars`をメモ欄の初期テキスト長から計算し直すよう修正。
- **商品詳細の「このお菓子を記録する」ボタン**(`lib/view/home.dart`の`ItemDetailScreen._buildContentSection`): 商品名の直下(価格の下)に追加。タップすると`PresentFormWidget`の新規作成フォームへ、商品名・ブランド名・カテゴリー・金額(税込)・画像を引き継いで遷移する。既存記録の編集(`initialPresent`)とは別の新しい`prefillFromItem`パラメータ(item_*キーの商品データ)を`PresentFormWidget`に追加し、新規作成のまま(削除ボタンは出ない・保存はinsert)で初期値だけ反映する設計にした。
- **絞り込みチップの選択状態**(`HomeFilterDialog`のカテゴリーチップ、`lib/view/home.dart`): 選択時の塗りが白地+テーマ色の枠のみで、未選択の淡いグレーとの対比がやや弱かったため、選択時の塗りを「テーマ色の不透明度12%」(`Theme.of(context).primaryColor.withValues(alpha: 0.12)`)に変更。枠線は従来通りテーマ色のまま。
- **同じブランドの小カード**: 商品詳細画面下部の「同じブランドの商品」カルーセルのカード幅を80px→120pxに拡大(商品名は既に`maxLines: 2`で2行までの実装だったため変更不要)。
- **絞り込み・並び替えアイコンボタンのタップ領域**(`lib/view/home.dart`の`_buildFilterAndSortRow`): 40×40pxで意図せずタップ領域が小さくなっていたのを48×48pxに拡大し、アイコンの下に11pxの「絞り込み」「並び替え」ラベルを併記した(`PopupMenuButton.icon`にColumn(アイコン+ラベル)を渡す形で実装)。検索欄・ゴミ箱アイコンの`IconButton`はもともと明示的な`constraints`指定が無く、デフォルトの最小タップ領域(48×48px)が確保されていたため変更不要だった。
- **賞味期限お知らせオフ時の表示統一**: 設定の「賞味期限のお知らせ」をオフにした場合、Memo一覧上部のバナー(`_PresentListState`内、`_expiryNotifEnabled`で既にガード済み)は非表示になっていたが、①Memoカード上の残り日数バッジ(`_buildExpiryBadge`)と②ヘッダーの日付イベント帯(`lib/services/date_event_service.dart`の`_personalEvents`が生成する「〇〇の賞味期限」イベント)はこの設定を見ておらず、オフにしても表示され続ける不統一があった。両方に`_expiryNotifEnabled`(date_event_service.dart側は`SharedPreferences`から直接`expiry_notification_enabled`を読む)のガードを追加し、3箇所とも設定に連動するよう統一した。

## 初回起動スプラッシュ画面（2026-12-23）
- 初回起動時にのみ、アプリの概要(ロゴ・一言説明・Search/Memo/Favの3機能紹介)を表示する`SplashOnboardingScreen`(`lib/view/splash_screen.dart`)を追加した。「はじめる」ボタンを押すとSharedPreferencesに`onboarding_seen`(bool)を保存し、以後は表示しない。
- 表示判定は`main.dart`の`_AppEntryGate`(StatefulWidget)が行う。`_AppRouterDelegate`の`onGenerateRoute`が組み立てていたルートを、従来の`MainApp()`直接生成から`_AppEntryGate()`経由に変更した。`initState`でSharedPreferencesを非同期に読み、判定が終わるまでの一瞬は白画面(`Scaffold(backgroundColor: AppColors.warmWhite)`)のみ表示してチラつきを防いでいる。
- ログイン有無・ゲスト/会員を問わず「このブラウザでこのアプリを開いたことがあるか」だけで判定する(ユーザー単位ではない。ログイン前に判定が必要なため)。

## 人物管理（who）
- `who`テーブルはログインユーザーのみが持つ（guestの「贈った相手」はSupabaseの`who`に行を作らず、ローカルのpresentデータ内に文字列として埋め込まれているだけ）。そのため`person_management.dart`・`person_service.dart`は未ログイン時は「ログインすると使えます」の案内のみを表示する。
- Memoの保存時は`AuthService.getOrCreateWho(uid, name)`が「同じuser_id×同じwho_name」の完全一致でwhoを検索し、無ければ新規作成する。**表記ゆれ（例:「田中さん」と「たなかさん」）は別人として別のwho_idが作られる**。これを解消するのが人物管理画面の「統合」機能（`PersonService.merge`）：統合元のwho_idが付いた`event`を全て統合先のwho_idへ付け替えてから、統合元の`who`行を削除する。
- 人物管理画面の「名前を編集」（`PersonService.rename`）は`who_name`を直接UPDATEするため、過去の記録も含めて全て新しい名前に切り替わる（`event.who_id`で紐付いているため、文字列を書き換えているmemo.dart側のテキスト欄経由の編集とは異なり、こちらは正しくリネームになる）。ただし既に同じ名前の人物が別行で存在する場合はエラーを返す（同名2行のままだと`getOrCreateWho`の`.maybeSingle()`が複数行ヒットで例外を起こすため）。この場合は統合を使うよう促す。
- 人物の削除（`PersonService.deletePerson`）は、その人物に紐づく`event`を全て削除し、どの`event`からも参照されなくなった`useritem`もあわせて削除する（memo.dartの単体削除処理と同じルール）。削除前に紐づく記録件数を確認ダイアログで表示する。
- 人物アイコン（`PersonIconService`）は`who_id`ではなく`who_name`（文字列）をキーにSharedPreferences（端末ローカル、Supabase同期なし）へ保存している。そのため名前変更時は`PersonIconService.renameKey`で紐付けを新しい名前へ移し替え、削除・統合で不要になった名前は`removeKey`で掃除している。
- **人物詳細画面**（`person_detail.dart`、人物管理の一覧の行をタップで遷移）: `PresentManagementService.getPresentsForWho(whoId)`（`_getAllPresentsFromSupabase`と同じevent/useritem/whoのJOINにwho_idの絞り込みを足したもの。返り値の形は同じなので記録をタップすればそのまま`PresentFormWidget`で編集できる）で記録一覧を取得し、画面内で件数・合計金額（贈った/もらった別）・よく選ぶジャンル・平均反応（★）を集計表示する。
- **誕生日リマインダー**: 元々未使用だった`who_birthday`列を人物詳細画面から編集できるようにした（`PersonService.updateBirthday`）。`PersonService.getUpcomingBirthdays()`が月日のみで「次の誕生日まで何日か」を計算し（年は無視、`daysUntilNextBirthday`）、14日以内に誕生日を迎える人物がいればHomeタブ上部に案内バナーを表示する（`home.dart`の`_HomeScreenState._buildBirthdayBanner`、タップでその人の詳細画面へ）。who同様ログインユーザーのみの機能。

## よくあるミス・注意事項
- itemテーブルのPKは `item_id`（`id`ではない）
- brandテーブルのPKは `brand_id`（`id`ではない）
- brandの外部キーは `brand_id`（`item_brandid`ではない）
- ジャンルはitemテーブルの `item_category`（`brand_genre`ではない）
- brandテーブルに`brand_genre`は存在しない
- Supabase Realtimeの`.stream()`は使わず`.select()`+FutureBuilderを使う
- Flutter webでhot reload（r）ではフォントが反映されないことがある → フルリスタート（R）
- `flutter clean && flutter pub get && flutter run -d chrome` でクリーンビルド

## 文字数・数値の上限（管理者向け情報。アプリ内UIには一切表示しない）
入力欄にはそれぞれ`maxLength`（`MaxLengthEnforcement.enforced`でハード制限）または金額・日数の上限バリデーションを設定している。制限値を変更する際は、下表と実装（`Constants`クラスや各フォームのバリデータ）の両方を必ず同期させること。

### alamode_app（`lib/view/memo.dart` / `lib/view/user.dart`）
| 画面・欄 | 上限 | 実装場所 |
|---|---|---|
| お菓子の名前（present_name） | 40文字 | `Constants.nameMaxLength` |
| ブランド・会社名（present_brand） | 30文字 | `Constants.brandMaxLength` |
| 相手の名前（who） | 30文字 | `Constants.brandMaxLength`（共用）|
| 金額（present_price） | ¥9,999,999 | `Constants.maxPrice` |
| メモ（present_memo） | 200文字 | `Constants.memoMaxLength` |
| プロフィール名（MyPageScreen） | 30文字 | `user.dart`内リテラル |
| お問い合わせ：お名前 | 30文字 | `user.dart`内リテラル |
| お問い合わせ：メールアドレス | 100文字 | `user.dart`内リテラル |
| お問い合わせ：お問い合わせ内容／正しい内容／不具合の内容 | 500文字 | `user.dart`内リテラル |
| 企業向け問い合わせ：会社名／ご担当者名 | 30文字 | `user.dart`内リテラル |
| 企業向け問い合わせ：メールアドレス | 100文字 | `user.dart`内リテラル |
| 企業向け問い合わせ：お問い合わせ内容 | 500文字 | `user.dart`内リテラル |

### admin_app（`lib/view/item/item_form_screen.dart` / `lib/view/brand/brand_form_screen.dart` / `lib/widgets/common_widgets.dart`）
| 画面・欄 | 上限 | 実装場所 |
|---|---|---|
| 商品名（item_name） | 40文字 | `item_form_screen.dart`内リテラル |
| ブランド・会社名（Autocomplete入力欄） | 30文字 | `item_form_screen.dart`内リテラル |
| 価格（税抜／税込10%） | ¥9,999,999 | `item_form_screen.dart`内バリデータ |
| 賞味期限（item_expirydate） | 999日 | `item_form_screen.dart`内バリデータ |
| 商品説明（item_description） | 300文字 | `item_form_screen.dart`内リテラル |
| コピーライト表記（item_copyright） | 150文字 | `item_form_screen.dart`内リテラル |
| ブランド名（brand_name） | 30文字 | `brand_form_screen.dart`内リテラル |
| 会社名（brand_company） | 30文字 | `brand_form_screen.dart`内リテラル |
| 公式サイトURL系（`UrlInputField`共通ウィジェット、brand/item両方で使用） | 500文字 | `common_widgets.dart`の`UrlInputField` |

## オフライン時のデータ保護・キャッシュ表示

### Memoタブ（`PresentManagementService`, `lib/view/memo.dart`）
- ログイン中ユーザーがMemoの新規保存・更新・削除を行おうとした際にSupabaseへの通信が失敗した場合、それぞれ例外を投げる代わりに`pending_sync_presents`（SharedPreferences、`_op`が`create`/`update`/`delete`のJSONエントリ）へキューイングし、`true`（オフライン保留）を返す。データは消えない。
- 未同期の`create`エントリ自体をオフライン中に再度編集・削除しようとした場合（サーバーにまだ行が存在しないためupdate/delete APIが使えない）は、`_mutatePendingCreate()`がキュー内のcreateエントリ自体を書き換える・取り除くことで対応する。
- キューは「保存・更新・削除時」「一覧取得時」など通信の機会があるたびに`syncPendingPresents()`で自動フラッシュを試みる（`connectivity_plus`等の追加パッケージには依存しない、日和見的な同期）。
- 一覧取得（`_getAllPresentsFromSupabase`）では、未同期の`delete`対象は結果から除外し、未同期の`update`内容は該当行に上書き反映してから表示する（オフライン中の編集・削除がすぐに一覧へ反映されるようにするため）。取得自体がオフライン等で失敗した場合は、直近成功時にキャッシュした`presents_cache_$uid`を表示にフォールバックする（何も出ない状態を避けるため）。
- 保留中のMemo（未同期の新規登録・自分自身がキューに残っている更新後データ）はカードのヘッダーに雲に斜線のアイコン（オフライン保存中）で示される。

### Home / Favoriteタブ（`lib/view/home.dart` / `lib/view/favorite.dart`）
- Homeの商品一覧（`_ItemListState._getFilteredQuery`）は取得成功のたびに`home_items_cache`（SharedPreferences）へ結果を保存し、取得失敗時はそのキャッシュを現在の並び替え条件で並び替え直してフォールバック表示する。フォールバック中は一覧上部に「最終取得: M/d HH:mm」を添えた小さな注意バナーを表示する。
- Favoriteタブも同様に、favorite登録商品の取得成功時に`favorite_items_cache`へ保存し、失敗時は現在お気に入り登録されているIDに絞ってキャッシュから表示する。
- どちらもキャッシュが無い場合（初回起動でオフラインなど）は素直にエラー表示のままとする（無理にダミーデータを出さない）。

### ログイン・新規登録・お問い合わせ（`lib/view/auth.dart` / `lib/view/user.dart`）
- `_parseError()`（auth.dart）・`_submitInquiry()`（user.dart）双方に`_isNetworkError()`判定を実装し、通信エラー（`SocketException`/`Failed to fetch`/`ClientException`/`TimeoutException`等を含む場合）は「ネットワークに接続できません。通信環境をご確認のうえ、もう一度お試しください。」という明確な案内を表示する。
- お問い合わせフォームは以前`mailto:`リンクでメールアプリを起動する方式だったが、`inquiry`テーブルへ直接insertする方式に変更した（メールアプリが無い環境でも送信できるようにするため）。

## セキュリティ・プライバシー（他ユーザーの情報が漏れないための対策）

### クライアント側の多重防御（RLSに加えて、アプリ自身も他人の行を操作できないようにする）
以下は本来Supabase側のRLS（Row Level Security）で保証されるべきだが、RLSの設定不備があった場合の保険として、Dartコード側でも明示的に`user_id`で絞り込んでいる。
- `memo.dart`の`_updatePresentInSupabase`/`_deletePresentFromSupabase`/`_respondToApproval`: `useritem`/`event`のupdate・deleteに`.eq('user_id', uid)`を必ず付与。
- `favorite_service.dart`の`toggle()`: `favorite`のdeleteに`.eq('user_id', uid)`を必ず付与。

### `useritem_public_image`ビュー（`item_image_service.dart`が使用、`0008_useritem_image_storage.sql`で定義、`0009`で更新）
- itemに画像が無い商品のフォールバック、および「食べログ的にユーザー投稿写真を他ユーザーにも見せる」機能のため、他ユーザーが登録したuseritemの画像（最大3枚）を表示する。これは意図的に他ユーザーの`useritem`データを一部参照する箇所。
- 公開の判断基準は「投稿時点で自動公開、ただしユーザーが投稿(イベント)単位で非公開に切り替え可能」（`useritem_public = true`の行のみ対象）。またuseritem_imageがSupabase Storageの実URL(`https://`で始まる)である行のみを対象とするフィルタも入っているため、ゲスト時代のローカル保存キー文字列が誤って公開されることはない。
- `useritem`テーブルには非公開のメモ・価格・ブランド名等も含まれるため、テーブルを直接クロスユーザーでselectする実装は絶対に避け、公開してよい列（`useritem_id`/`item_id`/`useritem_image`/`useritem_image2`/`useritem_image3`/`useritem_update`）だけに絞った専用ビュー経由でのみアクセスする。
- 不適切な画像への対応は事前審査ではなく事後の通報制（`ItemDetailScreen`のコミュニティ画像に「通報」ボタン→`inquiry`テーブルへ`inquiry_type: 'photo_report'`で記録→運営者が手動で該当`useritem_image`をnull化する運用）。
- `0007_inquiry_table.sql`で定義した`useritem_approved_image`ビュー（管理者確認済み＝`useritem_approved = true`限定）は別目的（公式itemとの紐づけ確認)のため引き続き存在するが、`item_image_service.dart`はもう参照していない。

### RLS現状（2026年に`pg_policies`で確認済み）
`user`/`who`/`useritem`/`event`/`favorite`はいずれも`《table》_own`という名前の`FOR ALL USING (auth.uid() = user_id)`ポリシー1本で保護されている。`with_check`列がnullでも問題ない: PostgreSQLの仕様上、ALL/UPDATE/INSERTポリシーで`WITH CHECK`を明示しない場合は`USING`句がそのまま`WITH CHECK`としても使われるため、insert/updateも実質的に「本人の`user_id`のみ」に制限されている。
`useritem`には上記に加えて管理者用の`useritem_admin_select_all`（SELECT）・`useritem_admin_update_item_id`（UPDATE、いずれも`is_admin`ユーザーのみ）が追加されているが、一般ユーザーの権限を広げるものではない。
このため、`item_image_service.dart`が以前直接`useritem`テーブルをクロスユーザーでselectしていた実装は、実際には**このRLSに阻まれて他ユーザーの承認済み画像を一件も取得できていなかった**（漏洩ではなく機能不全）。`useritem_approved_image`ビュー（postgresオーナー権限で実行されRLSの対象外）に切り替えたことで、意図通り機能するようになった。
`inquiry`は`inquiry_insert_anyone`（INSERT, with_check=true）のみで、select系ポリシーが無いことも確認済み。

### その他、把握しているリスクと対応状況
- **共有端末での残留データ**: 未ログイン（ゲスト）状態のMemo・お気に入りはブラウザのSharedPreferences（localStorage相当）にそのまま保存される。ログアウトしても自動では消えない（そもそもゲストデータはログイン状態と紐付いていないため）。共有PCで複数人が同じブラウザを使う場合、前の利用者のゲストデータが残る可能性がある。これは一般的なWebアプリのlocalStorageの性質上の制約であり、「新しい利用者」を検知する手段が無いため今回は対応していない。気になる場合は共有端末の利用者に「利用後はブラウザのデータを消去する」よう案内するのが現実的。
- **ゲスト（未ログイン）時の画像はクロスデバイス同期されない**: `0008_useritem_image_storage.sql`でSupabase Storage対応済みのため、**ログイン中ユーザーが投稿した画像は実URLとして保存され、他端末・他ユーザーからも見える**（意図通り）。一方、未ログイン(ゲスト)時はこれまで通りブラウザのSharedPreferences内にBase64/ローカルパスで保存されるため、その状態のままでは他端末から見えない。ログイン時に`auth_service.dart`の`migrateLocalData`経由で自動的にStorageへアップロードし直されるため、実質的な制約は「ログインするまでは自分の端末でしか見えない」だけになった。
- **`user_name`のデフォルト値がメールアドレス**: 新規登録直後、プロフィール名を編集するまでは`user.user_name`にメールアドレスがそのまま入る（`auth_service.dart`の`_ensureUserRecord`）。この値は本人のMyPageScreen以外には一切表示されないコードになっているため現状漏洩経路は無いが、`user`テーブルのRLSが正しく本人限定になっていることが前提となる（上記の要確認事項を参照）。
- **admin_app側のRLS**: item/brand/useritemへの管理者権限（is_admin）による書き込み・全件参照は`admin_app`側の関心事のため今回のセッションでは対象外。ただしalamode_app側の`useritem`テーブルに対する管理者向けポリシー（`useritem_admin_select_all`等、`0001_admin_and_favorites.sql`）と、今回追加した`useritem_approved_image`ビューは独立しているため、互いに干渉しない。

## リリース前対応状況

### アカウント削除（`user.dart`の`MyPageScreen._deleteAccount()`）
- クライアントからは`event`/`useritem`/`who`/`favorite`/`user`の本人の行をRLS(own-row)の範囲でその場で削除し、ローカルの関連SharedPreferencesキー（`data_migrated_$uid`等、`pending_sync_presents`）も削除する。
- `auth.users`（ログイン用の認証情報自体）の削除はサービスロールが必要でクライアントからはできないため、削除実行前に`inquiry`テーブルへ`inquiry_type: 'account_deletion'`で依頼を記録し、運営者がSupabaseダッシュボードから手動で認証ユーザーを削除する運用とする。
- そのため、運営側が認証情報を削除するまでの間に同じメールアドレス・パスワードで再ログインした場合、データが無い状態で利用が再開される点をユーザーに確認ダイアログ内で明示している。

### テスト・静的解析
- `analysis_options.yaml`が存在しておらず、`flutter_lints`（pubspecに記載済み）が実質有効になっていなかった（`flutter analyze`は常にDartデフォルトの最小ルールのみで実行されていた）ため追加した。有効化後に新たに顕在化した60件はほぼ`info`レベルのスタイル系（`prefer_const_constructors`/`library_private_types_in_public_api`等）と`use_build_context_synchronously`（非同期処理を挟んだ後のBuildContext使用、`mounted`チェックの徹底を推奨）で、緊急の修正は不要だが今後まとめて手を入れる価値がある。
- `home.dart`に残っていた本番用途外の`print()`4箇所は`homeLogger`（loggingパッケージ）経由に変更。`logging`パッケージはこれまで推移的依存に頼っていたため`pubspec.yaml`に直接依存として追加した。
- `test/`ディレクトリを新設し、ロジックが独立している箇所（`Utils.formatCurrency`/`normalizeString`/`generateUniqueId`、`AdUtils`の広告差し込みインデックス計算、`CommonWidgets`の条件文字列パース/組み立て）の単体テストを追加（`flutter test`で16件全て通過）。Supabase等の外部通信を伴う箇所は今回のテスト対象に含めていない。

### エラーの可視化
- `main.dart`で`Logger.root`にリスナーを設定していなかったため、`presentLogger`等の`.warning()`呼び出しがこれまでコンソールにすら出力されていなかった。`Logger.root.onRecord.listen(...)`を追加し、あわせて`FlutterError.onError`/`PlatformDispatcher.instance.onError`で捕捉されない例外もログに残すようにした。外部のクラッシュ収集サービス（Sentry等）は未導入。導入する場合はこのリスナー内から送信を追加すればよい。

### 広告（AdMob不可・AdSense実装はリリース後に対応）
- 本アプリはFlutter Web専用のため、モバイル専用SDKのGoogle Mobile Ads(AdMob)は利用できない。Web版で実際に広告を表示するにはGoogle AdSenseの審査通過（サイトが実際に公開されている必要がある）が必要なため、このセッションでは実際の広告配信は実装していない。
- リリース後にAdSense対応する方針のため、`main.dart`の`AdUtils.adsEnabled`（現状`false`）で広告枠の表示自体を止めている。ロジック（`calculateListItemCount`等）は残したままなので、実装時はフラグを`true`にするだけで有効化できる。プライバシーポリシーからもAdSenseの記載は一旦削除済み（`legal.dart`、導入時に改定する旨だけ記載）。
- `web/index.html`にAdSenseスクリプトタグの雛形をコメントアウトで用意した。審査通過後、コメントを外してpublisher IDに置き換え、ドメイン直下に`ads.txt`を追加し、`lib/main.dart`の`AdUtils.buildAdBanner()`（現状ダミー枠）を実際の広告枠に差し替え、`adsEnabled`をtrueにし、プライバシーポリシーにも記載を戻す必要がある。

### `inquiry`テーブルのスパム対策
`inquiry_insert_anyone`は未ログインでも誰でもinsertできる設計のため、荒らし投稿のリスクがある。
- **実装済み**（`user.dart`の`_ContactFormWidgetState`）: ハニーポット（人には見えない隠しフィールドに値が入っていたら送信を握りつぶす）と、直近送信から60秒のクールダウン。すべての問い合わせフォームが通る`_submitInquiry()`内で一元的にチェックしている。
- **未実装**（クライアント側だけでは防げない、`inquiry`テーブルへ直接APIでpostするタイプの荒らし用）: Supabaseのトリガー/関数でIPアドレスや時間帯あたりの件数を制限する（Edge Functionが必要になる可能性が高い）、reCAPTCHA等のCAPTCHA導入（外部サービスの登録が必要）。実際にこの種の荒らしが発生してから検討する。

### ユーザー投稿写真の公開機能（Supabase Storage対応、`0008_useritem_image_storage.sql` / `0009_useritem_multi_image_and_public_toggle.sql` / `0010_useritem_photo_approval.sql`）
- 画像の保存先はSharedPreferences（端末ローカル）ではなくSupabase Storage（`useritem-images`バケット、公開読み取り・本人フォルダのみ書き込み可）。ログイン中ユーザーの新規投稿（`memo.dart`の`_savePresent`）と、ゲストからログインへの移行時（`auth_service.dart`の`_migratePresentItem`）の両方でStorageへアップロードする。ゲストのまま使い続ける画像は従来通り端末ローカル保存のまま（同期対象ではないため）。アップロード時（`saveImageLocally`/`uploadImageToStorage`、共通処理は`_processImage`）は常に一度デコード→再エンコードを通すことで、撮影位置情報(EXIF)を保存時に除去している。
- Memoで選べる最大3枚の画像は、`useritem_image`/`useritem_image2`/`useritem_image3`の3列すべてに保存される。`useritem_public_image`ビュー・`item_image_service.dart`・`ItemDetailScreen`の画像カルーセルも3枚とも表示できる。
- **方針（2026-12-18変更）: 運営の承認制をやめ、自動公開＋通報による取り下げ方式にした。** `0010`時点では「公開オンにしてもpending（審査中）になるだけで、運営がSupabase側で手動承認するまで公開されない」仕様だったが、実際には承認作業の運用（admin_app側の管理画面）が未着手のままで写真が一件も公開されない状態が続いていたため、`0013_photo_auto_publish_and_report_hide.sql`で以下に変更した。
  - 公開できるのは**Searchの商品(`item_id`)に紐づき、かつユーザー自身がその紐づけを確認済み(`useritem_approved = true`)の記録の写真のみ**（自由入力の記録は対象外）。`memo.dart`の`_PresentFormWidgetState._isEligibleForPublicPhoto`で判定し、非対象の場合はトグル自体を出さず理由を表示する。
  - 公開される情報は**写真・金額・年月（日は出さない）のみ**。相手の名前・感想・評価・贈った/貰ったの区別は一切公開しない。投稿者名も出さず「ユーザーの写真」とだけ表示する。
  - **初期値は非公開**（`useritem_public`列自体のデフォルトは`0010`でfalseのまま）。ユーザーがトグルをオンにすると、事前審査なしで即座に`useritem_public_status`列（`private`/`approved`の2値。`pending`は使わなくなった）が`approved`になり、`useritem_public_image`ビュー（`item_id is not null`かつ`useritem_public_status = 'approved'`、価格・年月も表示）に乗って公開される（`_PresentFormWidgetState._computeNextPublicStatus`）。状態（非公開/公開中）はMemoの登録・編集画面にバッジで表示する（`_buildPublicStatusBadge`）。
  - **通報3件で自動非表示**: `inquiry`テーブルに`useritem_id`列（`0013`で追加、`photo_report`時のみ設定）を追加し、`useritem_public_image`ビューの条件に「同一`useritem_id`への`inquiry_type = 'photo_report'`が3件未満」を追加した。運営の手動対応を待たずにビューから自動的に除外される（行自体は残るため、通報が取り下げられる＝他の通報が無くなるような運用は現状想定していない。3件以上の通報が付けば非表示のまま）。
  - 公開をオフにする、記録を削除する、アカウントを削除するといずれもSearchから表示されなくなる（ビューがuseritemテーブルへのライブSELECTのため、行が無くなるか条件を満たさなくなれば即座に反映される）。
  - 商品ページには、ユーザー投稿写真を表示している間だけ「価格や内容はユーザー投稿の情報をもとにしています。変更される場合がありますので、正確な情報は店舗・公式サイトでご確認ください。」という注釈を表示する（`_buildCommunityPhotoCaption`）。ゲスト（未ログイン）でもこの表示・通報ボタンともにログイン状態による出し分けは行っていない（`home.dart`の`ItemDetailScreen`に`isLoggedIn`判定は無く、コミュニティ写真が存在すれば誰にでも表示される）。
  - 利用規約（第5条）に、公開を選んだ写真の表示許可・運営による非公開化・取り下げ方法を明記済み（通報3件での自動非表示について追記が必要であれば別途対応）。
- **初回ログイン時の周知**: ログイン・新規登録画面の両方に常設の注意書き（`auth.dart`の`_buildPhotoPublishNotice`）を表示し、加えて初回ログイン完了後に一度だけポップアップでも案内する（`main.dart`の`_maybeShowPhotoPublishNoticeDialog`、`photo_publish_notice_seen_$uid`で表示済み管理）。いずれも「オンにするとすぐ公開」「初期値は非公開」「通報により自動非表示」である旨に更新済み。
- 不適切な画像への対応は、通報（`ItemDetailScreen`のコミュニティ画像に「通報」ボタン→`inquiry`テーブルへ`inquiry_type: 'photo_report'`・`useritem_id`付きで記録）のみで、事前審査は行わない。

## iOS/Androidアプリ化

**方針**: まずiOSをリリースする。Androidはユーザー側に実機が無く優先度が低いため、ビルドが通ることだけ確認済みで止めてある。

### 現状
- **Android**: `com.alamode.app`としてビルド設定済み。別セッションでAndroid SDKを導入し、`flutter build apk --debug`/`--release`とも成功を確認済み（`8e23ee9`、`gradlew`の実行権限と`gradle.properties`の修正込み）。Google Play Consoleアカウントは未登録。実機確認・ストア申請は今は進めない。
- **iOS**: `com.alamode.app`としてbundle ID等は設定済みだが、**実際のビルド・実機確認はこのセッション（Linux環境）では一切できない**。Xcodeが使えるMac環境でのみ検証可能。Apple Developer Programアカウントは未登録。
  - 対応済み: bundle ID、表示名（"a la mode"）、アプリアイコン、起動画面（LaunchImage、以前は空のプレースホルダーのままだった）、`NSCameraUsageDescription`/`NSPhotoLibraryUsageDescription`（image_picker使用に必須、無いと即クラッシュする）、不要だった`NSAllowsArbitraryLoads`（ATS全面無効化）の削除。
  - 未対応（Macでの作業が必要）: 実機/シミュレーターでのビルド確認、署名設定（Apple Developer Programのチーム登録後）、CocoaPodsの`ios/Podfile`は`flutter build ios`等をMac上で初めて実行した際にFlutterが自動生成する（Linux環境では生成されないのが正常）。
  - 未検討: Supabaseのメール確認・パスワードリンクを開いた際、現状はWeb版のURLへ遷移する想定になっている（`redirectTo`未指定）。ネイティブアプリに直接ディープリンクで戻したい場合は、カスタムURLスキームの登録（iOS: `CFBundleURLTypes`、Android: intent-filter）とSupabase側の「Redirect URLs」追加設定の両方が必要。現時点では「メールのリンクはブラウザで開く」動作で機能はするため、必須ではなく将来の改善項目。

### App Store Connect「App Privacy」の下書き（審査申請時に入力する項目の棚卸し）
実際にアプリが収集しているデータをもとに整理。Appleの項目名・分類は審査時期によって変わりうるため、申請直前に最新のApp Store Connect画面と突き合わせること。

| 収集するデータ | Appleの分類（目安） | ユーザーに紐づくか | 用途 |
|---|---|---|---|
| メールアドレス | Contact Info: Email Address | 紐づく（アカウント） | App機能、アカウント管理 |
| プロフィール名（user_name、初期値はメールアドレス） | Contact Info: Name | 紐づく | App機能 |
| 生年月日・性別（任意入力） | Other Data | 紐づく | App機能（本人のみ閲覧） |
| プロフィール画像・投稿写真（useritem_image等） | User Content: Photos or Videos | 紐づく | App機能（ログイン中は他ユーザーにも表示されうる、投稿単位で非公開化可） |
| お菓子の記録内容（名前・ブランド・価格・メモ・リアクション等） | User Content: Other User Content | 紐づく | App機能 |
| お気に入り登録 | User Content: Other User Content | 紐づく | App機能 |
| お問い合わせ内容（お名前・メールアドレス・本文） | Contact Info + User Content: Customer Support | 紐づく場合あり（未ログインは紐づかない） | カスタマーサポート対応 |
| 端末情報・OSバージョン・アプリバージョン・エラーログ | Diagnostics | 原則紐づかない | アプリの安定運用・不具合対応 |
| IPアドレス・アクセス日時 | Identifiers / Diagnostics | 原則紐づかない | 不正利用防止、安定運用 |

- **トラッキング（Appleの定義=他社の広告・計測目的でのデータ共有/突合）**: 現時点では「トラッキングは行っていない」と回答できる（第三者広告SDK・解析SDKは未導入）。
- **将来の注意点**: リリース後にGoogle AdSenseを実装する際は、この回答を見直す必要がある（広告配信のためのトラッキングに該当する場合、ATT(App Tracking Transparency)のプロンプト実装と`NSUserTrackingUsageDescription`の追加、App Privacyの回答修正が必要になる）。
- **削除申請の導線**: Apple審査ではアプリ内からのアカウント削除導線が必須（本アプリは`user.dart`の`MyPageScreen._deleteAccount()`で対応済み）。
