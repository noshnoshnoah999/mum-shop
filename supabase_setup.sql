-- ============================================================
-- Food Shopping app — one-time Supabase setup (fresh install)
-- Then also run supabase_v6_upgrade.sql.
-- Run this once in the SHARED project's SQL editor:
--   Supabase dashboard → project epaiazxcdcseijkhrncm → SQL Editor → New query → paste → Run
-- It creates an ISOLATED table just for the shopping app. It does
-- NOT touch nudge_data or study_data.
-- ============================================================

create table if not exists public.shop_data (
  user_key   text primary key,
  data       jsonb       not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

-- Row Level Security: on, but scoped ONLY to this table.
alter table public.shop_data enable row level security;

-- The app uses the public anon key and identifies a household by its
-- share code (user_key). The anon key alone is not a secret (it's
-- shipped to the browser by design), so these policies additionally
-- require the caller to send the matching share code in an
-- 'x-shop-key' request header — only someone who already knows a
-- household's share code can read or write that household's row.
-- Applies only to shop_data — other tables are unaffected.
drop policy if exists "shop anon read"   on public.shop_data;
drop policy if exists "shop anon insert" on public.shop_data;
drop policy if exists "shop anon update" on public.shop_data;

create policy "shop anon read" on public.shop_data
  for select
  using (user_key = (current_setting('request.headers', true)::json->>'x-shop-key'));

-- No INSERT policy on purpose (v6): the caller controls both sides of that check,
-- so it let anyone create unlimited rows. New households are created through
-- shop_create_household() — run supabase_v6_upgrade.sql after this file.

create policy "shop anon update" on public.shop_data
  for update
  using (user_key = (current_setting('request.headers', true)::json->>'x-shop-key'))
  with check (user_key = (current_setting('request.headers', true)::json->>'x-shop-key'));

-- Optional: keep updated_at fresh on every write.
create or replace function public.shop_touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

drop trigger if exists shop_touch on public.shop_data;
create trigger shop_touch before update on public.shop_data
  for each row execute function public.shop_touch_updated_at();
