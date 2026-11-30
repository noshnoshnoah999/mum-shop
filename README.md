# Food Shopping

A shopping app for Mum: one shared list on two phones, meals that fill the list,
and a food budget that tracks real receipts.

**Live:** https://noshnoshnoah999.github.io/mum-shop/

Single-file PWA (vanilla JS, no build step). localStorage-first, syncs both phones
through the shared Supabase project. See [HANDOFF.md](HANDOFF.md) for how it works.

## What it does

- **List** — type several items at once (`milk, eggs, onion x2`), or tap a usual
  item. Grouped by aisle in the order you walk the shop. Ingredients show which
  meal they are for: *Onion ×2 · Bolognese · Hamburg*.
- **Shopping** — just tick things as they go in the basket. A progress bar appears
  with one **Done shopping** button; anything not bought stays for next time.
- **Plan** — meals you mean to cook soon. No day needed.
- **Meals** — save a dish with its ingredients once. **Add to list** lets you
  untick what you already have (remembered next time).
- **Budget** — how much is left this week and this month. Spending comes only from
  receipts: tap **🧾 Receipt**, take a photo, Claude reads the total, you check it
  (Save unlocks after 3.5 s), done. Or type the total.
- **Two phones** — same share code on both (Settings). Mum's and Noah's changes merge.
- Bilingual (English / 日本語), works offline in the shop.

## Setup

1. `supabase_setup.sql` (fresh install only) and `supabase_v6_upgrade.sql` in the
   Supabase SQL editor.
2. Receipt reading: deploy `supabase/functions/read-receipt` and add the
   `ANTHROPIC_API_KEY` secret — steps in HANDOFF.md. Without it the app still works;
   receipts are typed in.
3. GitHub Pages redeploys on every push to `main`.
