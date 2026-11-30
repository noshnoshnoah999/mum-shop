-- ============================================================
-- Food Shopping v6 — one-time database upgrade
-- Run ONCE in: Supabase dashboard → project epaiazxcdcseijkhrncm → SQL Editor → New query → paste → Run
-- Touches ONLY shop_data and a new shop_receipt_log table. nudge_data and study_data are not affected.
--
-- Run it AFTER both phones have opened the v6 app at least once. (Older v5 builds
-- save with an "upsert", which needs the insert policy this script removes.)
-- ============================================================

-- 1. Close the open INSERT hole.
--    The old policy compared user_key with the x-shop-key header, but the caller sets
--    BOTH, so anyone with the public anon key could create unlimited rows. v6 only
--    UPDATES its existing row, so it no longer needs this policy.
drop policy if exists "shop anon insert" on public.shop_data;

-- 2. New households are created through this function instead, which only accepts a
--    properly formatted share code and refuses once the table holds 10 rows.
create or replace function public.shop_create_household(p_key text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_key is null or p_key !~ '^[2-9A-HJKMNP-TV-Z]{4}(-[2-9A-HJKMNP-TV-Z]{4}){4}$' then
    return false;
  end if;
  if (select count(*) from public.shop_data) >= 10 then
    return false;
  end if;
  insert into public.shop_data(user_key, data) values (p_key, '{}'::jsonb)
  on conflict (user_key) do nothing;
  return true;
end $$;
revoke all on function public.shop_create_household(text) from public;
grant execute on function public.shop_create_household(text) to anon;

-- 3. Cap how big one household's data can get (about 3 MB).
alter table public.shop_data drop constraint if exists shop_data_size;
alter table public.shop_data add constraint shop_data_size check (pg_column_size(data) < 3000000);

-- 4. Log used by the read-receipt Edge Function to limit reads per household per day.
--    RLS on with NO policies = the public anon key cannot read or write it at all;
--    only the Edge Function (service role) can.
create table if not exists public.shop_receipt_log (
  id       bigserial primary key,
  user_key text        not null,
  at       timestamptz not null default now()
);
alter table public.shop_receipt_log enable row level security;
create index if not exists shop_receipt_log_key_at on public.shop_receipt_log(user_key, at);

-- 5. Check: you should see the "read" and "update" policies only (no "insert").
select policyname, cmd from pg_policies where tablename = 'shop_data';
