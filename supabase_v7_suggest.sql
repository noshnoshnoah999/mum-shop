-- ============================================================
-- Food Shopping - budget suggester (2026-12-05)
-- Run ONCE in the Supabase SQL editor (project epaiazxcdcseijkhrncm), or with
--   supabase db query --linked -f supabase_v7_suggest.sql
-- Touches ONLY a new table, shop_suggest_log. shop_data, shop_receipt_log,
-- nudge_data and study_data are not affected.
-- ============================================================

-- Rate-limit log for the suggest-budget Edge Function (max 5 asks per household per day).
-- RLS on with NO policies: the app cannot read or write it; only the Edge Function
-- (service role) can.
create table if not exists public.shop_suggest_log (
  id       bigserial primary key,
  user_key text        not null,
  at       timestamptz not null default now()
);
alter table public.shop_suggest_log enable row level security;
create index if not exists shop_suggest_log_key_at on public.shop_suggest_log(user_key, at);

-- Check: should return one row, rowsecurity = true.
select tablename, rowsecurity from pg_tables where tablename = 'shop_suggest_log';
