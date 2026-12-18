-- ============================================================================
-- ユーザー投稿写真の公開方式を「運営の承認制」から「自動公開＋通報による
-- 取り下げ」に変更する（2026-12-18 修正指示）。
--
-- 背景: 0010で導入した承認制（ユーザーが公開をオンにしても、運営が
-- useritem_public_statusを手動でapprovedに更新するまでSearchに出ない）は
-- 運営側の確認作業が必要で、実質的に写真が公開されない状態が続いていた。
-- 今回、事前審査をやめて「オンにした時点で即座に公開」に変更し、
-- 代わりに同一写真への通報が3件に達した場合は自動的に非表示にすることで
-- 事後の抑止力とする。
--
-- クライアント側の変更（lib/view/memo.dart）: 公開トグルをオンにした際、
-- useritem_public_statusを'pending'ではなく'approved'に直接設定するように
-- 変更済み。本マイグレーション自体はDBスキーマ側（通報件数での自動非表示）
-- のみを担当する。
--
-- 実行方法: Supabaseダッシュボード > SQL Editor に貼り付けて実行してください。
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. inquiryテーブルに、どのuseritem(写真)への通報かを構造化して記録する
--    列を追加する。これまではinquiry_content内に
--    「useritem_id: xxx の写真を通報」という自由文として埋め込むのみで、
--    件数集計に使えなかったため。
--    photo_report以外のお問い合わせでは常にnullのまま。
-- ----------------------------------------------------------------------------
alter table inquiry
  add column if not exists useritem_id uuid references useritem(useritem_id);

-- ----------------------------------------------------------------------------
-- 2. 公開閲覧用ビューを更新する。
--    - 承認状態(useritem_public_status = 'approved')かつSearchの商品に
--      紐づく、という条件はそのまま維持する
--      （クライアント側が公開オン時に直接approvedへ設定するようになる
--      ため、実質「ユーザーが公開をオンにした時点」を意味するようになる）。
--    - 新たに、同一useritem_idへのphoto_report通報が3件以上ある場合は
--      一覧から除外する（事前審査の代わりの事後抑止）。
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
  and (
    select count(*) from inquiry i
    where i.inquiry_type = 'photo_report' and i.useritem_id = u.useritem_id
  ) < 3
group by u.useritem_id, u.item_id, u.useritem_image, u.useritem_update,
         u.useritem_image2, u.useritem_image3, u.useritem_price;

grant select on useritem_public_image to anon, authenticated;
