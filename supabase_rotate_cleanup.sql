-- ============================================================
-- Shopping app — one-time cleanup after rotating the share code
-- Run this ONCE in the SHARED project's SQL editor:
--   Supabase dashboard → project epaiazxcdcseijkhrncm → SQL Editor → New query
--
-- WHY THIS EXISTS
-- The share code 'shop-mum-7c1e2f04' was hard-coded into index.html, which
-- GitHub Pages serves publicly. Anyone who opened the site could read that code
-- out of the page source and then read *or write* this row — the whole shopping
-- list, saved prices, spend history, request photos, and the weekly schedule
-- (school days and home-by times). The RLS policies in supabase_setup.sql are
-- correct; they just cannot help when the code they check is published.
--
-- index.html no longer uses that code (see BURNED_KEYS) and refuses to accept it
-- if typed in. But the row itself is still sitting in the table, still readable
-- by anyone who kept a copy of the old code. This removes it.
--
-- BEFORE RUNNING
--   1. Both phones moved to the new code.
--   2. Both phones can see each other's list.
-- This deletes the old data permanently. It touches ONLY that one row —
-- nudge_data and study_data are not affected.
-- ============================================================

-- 1. Look before deleting. Expect exactly one row.
select user_key,
       updated_at,
       pg_column_size(data) as bytes
from public.shop_data
where user_key = 'shop-mum-7c1e2f04';

-- 2. Delete it.
delete from public.shop_data
where user_key = 'shop-mum-7c1e2f04';

-- 3. Confirm what is left. You should see only your new code.
select user_key, updated_at
from public.shop_data
order by updated_at desc;
