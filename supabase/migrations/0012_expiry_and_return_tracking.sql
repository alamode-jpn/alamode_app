-- ============================================================================
-- 「賞味期限の見守り」「お返しの目安と時期」機能のための列を追加する。
--
-- useritem_best_before: 「貰った」記録の実際の賞味期限(日付)。
--   既存のuseritem_expirydate(商品の賞味期限の目安・日数)とは別物であり、
--   そちらを置き換えない。あくまで個々の記録の実際の日付を本人が入力する。
-- useritem_eaten: 食べ終わった(賞味期限の見守り通知の対象から外す)。
-- useritem_return_done: お返し済み(お返しリマインドの対象から外す)。
--
-- 実行方法: Supabaseダッシュボード > SQL Editor に貼り付けて実行してください。
-- ============================================================================

alter table useritem
  add column if not exists useritem_best_before date,
  add column if not exists useritem_eaten boolean not null default false,
  add column if not exists useritem_return_done boolean not null default false;
