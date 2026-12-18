-- ============================================================================
-- 「相手カルテ」機能: 人物(who)ごとに関係性・好み・苦手・アレルギー・
-- お酒可否・予算帯を登録できるようにする。
--
-- これらの項目は贈答相手についての個人情報であり、既存の写真公開仕様
-- (useritem_public_image: 写真・金額・年月のみを公開)には一切関与しない
-- (whoテーブル自体がuseritem_public_imageビューから参照されていない)。
--
-- who_allergy は「未入力」と「アレルギーなし」を区別する:
--   NULL      = 未入力(まだ確認していない)
--   ''(空文字) = 本人が「アレルギーなし」と明示的に回答した
--   それ以外   = アレルギーの内容
--
-- 実行方法: Supabaseダッシュボード > SQL Editor に貼り付けて実行してください。
-- ============================================================================

alter table who
  add column if not exists who_relationship text,
  add column if not exists who_preference_tags text[] not null default '{}',
  add column if not exists who_preference_note text,
  add column if not exists who_dislike_tags text[] not null default '{}',
  add column if not exists who_dislike_note text,
  add column if not exists who_allergy text,
  add column if not exists who_alcohol_ok text not null default 'unknown'
    check (who_alcohol_ok in ('yes', 'no', 'unknown')),
  add column if not exists who_budget_min integer,
  add column if not exists who_budget_max integer;
