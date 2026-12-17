-- ============================================================================
-- Searchの商品写真としてユーザー投稿写真を表示する機能に、運営の承認制を
-- 導入する。
--
-- 背景: これまでuseritem_public（投稿者本人の「公開したい」という意思表示、
-- 初期値true）がtrueかつ画像がStorage URLであれば即座に公開されていたが、
-- 事後の通報制のみでは不十分と判断し、「運営の確認後に公開」という
-- 承認フローに変更する。あわせて、公開対象をSearchの商品(item)に
-- 紐づいた記録に限定し（自由入力の記録は対象外）、公開する情報に
-- 金額・年月（お菓子の状態のおおよその目安）を追加する。
--
-- 実行方法: Supabaseダッシュボード > SQL Editor に貼り付けて実行してください。
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. 承認状態を表す列を追加する。
--    private = 非公開（初期値。ユーザーが公開をオンにしていない、または
--              オフに戻した状態）
--    pending = 審査中（ユーザーが公開をオンにしたが、まだ運営が未確認）
--    approved = 公開中（運営が確認し、Searchに表示されている）
--
--    既存行は、新しい承認フローのもとでは一律「まだ審査されていない」
--    ものとして扱うため、useritem_publicの値に関わらずすべてprivateで
--    初期化する（＝運営が未確認の写真が、この変更の適用と同時に
--    公開中として扱われてしまうことを防ぐ）。
-- ----------------------------------------------------------------------------
alter table useritem
  add column if not exists useritem_public_status text not null default 'private'
    check (useritem_public_status in ('private', 'pending', 'approved'));

update useritem set useritem_public_status = 'private';

-- 新規投稿の初期値を非公開にする方針変更（以前はtrueだった）。
-- useritem_public_status側が実質的な公開状態を管理するため、この列自体は
-- 後方互換のために残すのみで、新しいコードはuseritem_public_statusを見る。
alter table useritem
  alter column useritem_public set default false;

-- ----------------------------------------------------------------------------
-- 2. 公開閲覧用ビューを更新する。
--    - 承認済み(approved)かつ、Searchの商品(item_id)に紐づいた行のみに限定
--      （自由入力の記録は対象外）。
--    - 公開する情報に金額(useritem_price)と年月(useritem_year_month、
--      「お菓子の状態のおおよその目安」用。年月までで日は出さない)を追加。
--      年月はeventテーブルのevent_date（ユーザーが選んだ実際の出来事の日付）
--      を使う。1つのuseritemに複数のeventが紐づくことは現状の仕様上
--      想定していないが、念のためMIN(event_date)を採る。
--    注意: CREATE OR REPLACE VIEWは既存の列名・並び順を変更できない
--    （PostgreSQLの制約、エラー42P16）ため、新しい列は末尾に追加する。
-- ----------------------------------------------------------------------------
create or replace view useritem_public_image as
select u.useritem_id, u.item_id, u.useritem_image, u.useritem_update,
       u.useritem_image2, u.useritem_image3,
       u.useritem_price,
       to_char(min(e.event_date), 'YYYY-MM') as useritem_year_month
from useritem u
left join event e on e.useritem_id = u.useritem_id
where u.useritem_public_status = 'approved'
  and u.item_id is not null
  and u.useritem_image like 'https://%'
group by u.useritem_id, u.item_id, u.useritem_image, u.useritem_update,
         u.useritem_image2, u.useritem_image3, u.useritem_price;

grant select on useritem_public_image to anon, authenticated;
