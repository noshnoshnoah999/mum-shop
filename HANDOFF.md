# Food Shopping — Handoff Document

*Last updated: 2026-11-30 · v6*

*(Was "Sour Tomato Girl" in v5, "Supermarket Shopping" before that. Same repo, same URL.
The version stamp at the bottom of Settings reads `Food Shopping · v6.2` — that is how to
confirm a deploy reached a phone.)*

---

## Why v6 exists

Mum stopped using the app ("no time"). Noah talked it through with her on 2026-11-30.
What she said, and what changed because of it:

| Mum said | v6 change |
|---|---|
| Typing prices for each item is a hassle; she knows roughly what things cost | **No per-item prices anywhere.** No price buttons, no "how much was it?" pop-ups, no estimated total. |
| She wants to see "¥4,000 left this week" go down after each shop, and what's left in the month | **Budget tab** + a strip on the List. Spending comes **only from receipt totals**. |
| She photographs receipts to remember spend; wants the app to read them | **🧾 Receipt** button on every screen. Photo → Claude reads the 合計 → she checks it → Save (locked for 3.5 s). Typing works too. |
| She shops at ヤオコー and 肉匠かみむら | Each receipt is tagged with the shop; Budget shows per-shop totals. |
| She plans "karaage, Bolognese… sometime next week", never a day | **Plan** is an undated list. A meal goes onto the list in one step. |
| Consommé isn't bought every week | Ingredient picker: untick what you have. Unticks are remembered per meal. |
| She writes "chicken thigh (karaage)", "onion ×2" for two dishes | List rows show what each item is for: *Onion ×2 · Bolognese · Hamburg*. |
| Shopping mode was messy | No start step. Tick → progress bar → one **Done shopping** button. |
| Grey text was unreadable ("Your list is empty…", "Sort by aisle…") | All text colours checked for contrast. Muted text went from 2.99:1 to 6.81:1. |
| She doesn't use the Schedule tab | Removed; Budget took its place. |

Also in v6: simpler aisle names (below), rename, saved-items clean-up, drag-to-reorder aisles, share code hidden behind
**Show**, several sync bugs fixed (below), and the Supabase INSERT hole closed.

---

## Tech stack

| Layer | Detail |
|---|---|
| Frontend | Vanilla JS + HTML + CSS, **single file** (`index.html`) — no build step |
| Hosting | GitHub Pages (`noshnoshnoah999/mum-shop`) |
| Sync | Supabase REST (project `epaiazxcdcseijkhrncm` = the StudyTracker project, table `shop_data`) |
| Receipt reading | Supabase Edge Function `read-receipt` → Claude API (`claude-sonnet-5-5`) |
| Offline | `sw.js` — network-first for the page, cache fallback. Cache name `foodshop-v6`. |
| State | `localStorage('shopping_state_v1')` is the source of truth; Supabase is the shared mirror |
| Identity | `localStorage('shop_role')` per device (`Mum` = primary, `Noah` = secondary) |

## File map

```
mum-shop/
├── index.html                         ← the whole app
├── manifest.json                      ← name "Food Shopping", home-screen label "Shopping"
├── sw.js                              ← service worker
├── make_icons.py                      ← regenerates icons (Pillow)
├── supabase_setup.sql                 ← fresh install only
├── supabase_v6_upgrade.sql            ← RUN ONCE for v6 (see below)
├── supabase_rotate_cleanup.sql        ← historical (Aug 2026 rotation)
├── supabase/functions/read-receipt/index.ts  ← receipt-reading Edge Function
└── HANDOFF.md, README.md
```

## State shape (`S`)

```js
{
  list:      [{id, name, qty, unit, cat, checked, checkedAt, addedBy, addedAt, for:{Bolognese:1}}],
  catalog:   { normName: {name, cat, unit, fav, count, lastAdded} },   // "saved items" — no prices
  meals:     { id: {id, name, ings:[{name,qty}], skip:{normName:true}} },
  planned:   [{id, mealId, name, at, listedAt}],                        // undated plan
  overrides: { normName: catId },                                        // remembered aisle choices
  cats, catOrder, aislesAt,                                              // aisles + their own clock
  requests:  [...],                                                      // "Can you get this?" (Noah → Mum)
  spend:     [{id, at, total, shop, by, src:'photo'|'typed'}],           // receipts only
  tombs:     { id | 'cat:<key>' | 'meal:<id>': deletedAt },
  migrations:{ v6plan, v6aisles, v6items, v6aisles2 },
  settings:  { lang, currency, shareKey, monthlyBudget, shops, lastShop, members, _ts:{field:time} },
  updatedAt
}
```
Removed in v6 (deleted on load): `session`, `schedule`, `plan`, `settings.aisle/weekBudget/store`,
and `price/lastPrice` on catalog entries.

## Budget maths (`budgetInfo()`)

- Weeks run Monday–Sunday, **cut at the month boundary** (so 1–6 Dec 2026 is a 6-day week).
- On the first day of each week-part:
  `allowance = (monthly budget − spent this month before today's week) × days in this week-part ÷ days left in the month`
- The allowance is then **fixed for that week**. Receipts lower "left this week"; they never
  change the allowance itself. Unspent money flows into the remaining weeks automatically.
- Example, ¥60,000 in December: 1–6 Dec gets ¥11,613. Spend ¥11,000 → ¥613 left that week.
  7–13 Dec gets (60,000 − 11,000) × 7 ÷ 25 = ¥13,720.
- **The v5 bug:** v5 recalculated the weekly figure after every shop while still counting the
  current week as "to come", and the month's spend came from saved item prices (often ¥0
  or stale). Both are gone.

## Receipts

`openReceipt()` → shop picker → photo (`capture="environment"`) or "Type the total".
Photos are resized to 1568 px JPEG and sent to the Edge Function with the share code.
The returned total fills a big number box; **Save stays disabled until a non-empty total
has been on screen for `CONFIRM_MS` = 3500 ms** (countdown shown on the button; clearing
the box restarts it). If reading fails for any reason, she types it — same lock.
Receipt photos are **not stored** (they would bloat the synced row); only the total, shop,
date and who added it. Tap a receipt on the Budget tab to edit or delete it.

### Receipt reading — one-time setup (Noah)

1. Make an Anthropic API key at console.anthropic.com. **Set a monthly spend limit** there
   (e.g. $5). Cost is roughly ¥1–2 per receipt.
2. Supabase dashboard → project `epaiazxcdcseijkhrncm` → **Edge Functions → Secrets** →
   add `ANTHROPIC_API_KEY`. Paste the key there only — never into the app, a chat, or git.
3. **Edge Functions → Deploy a new function → Via editor**, name it exactly `read-receipt`,
   paste `supabase/functions/read-receipt/index.ts`, Deploy. Leave "Verify JWT" on.
4. Run `supabase_v6_upgrade.sql` (it creates the `shop_receipt_log` table the function uses).

Protection in the function: CORS limited to the GitHub Pages origin; the share code must
match an existing household; 40 reads per household per 24 h; image size and type checked;
Claude's answer is forced through a tool schema and range-checked; upstream errors are
never echoed back. The function returns `{ok, total, store, date}` only.

## Budget suggester, spending chart, grouped receipts (v6.1, 2026-12-05)

Why: the household kept going over budget, and Noah's older sister moved in on 5 Dec, so
food is now bought for 3 instead of 2. All of it is on the Budget tab, below the week/month cards.

- **Pot switch** (Total / ヤオコー / かみむら etc) applies to the chart, the suggestion and
  Claude's card. Per phone, not synced (`localStorage['shop_ui']`).
- **Spending chart**: horizontal bars (full yen amounts, big text, easy for Mum), last 8
  Saturday–Friday weeks or last 4 budget months. Dark line = that week's/month's budget;
  green under, coral over, grey = away week. Tap a week to mark it unusual / normal.
- **App suggestion** (`localSuggestion()`): average of the last 8 *normal* weeks (complete,
  not away, from real receipts; v5 `type` rows are estimates and are ignored) times the
  weeks in the next budget month, per pot, rounded to ¥1,000. With no normal week yet it
  offers the current budget's weekly amount as a "starting point only".
- **No people count / ×1.3 factor** (removed in v6.2, same day). Noah chose receipts only:
  there was no normal 2-person week to learn a factor from, and using the last 8 normal
  weeks follows any household change by itself. `settings.household` may still exist on
  phones from v6.1; it is ignored and deliberately NOT deleted (an old build would sync it
  back and the phones would keep re-pushing). Household changes go in the Ask Claude note.
- **Unusual weeks** (`S.weekFlags[saturdayIso] = {away, at}`, per-key newest wins in
  `mergeState`). Migration `v7budget` marks the week of Sat 28 Nov (Hokkaido trip
  Mon 30 Nov – Wed 2 Dec). Flags only affect suggestions, not the weekly budget maths.
- **Ask Claude**: confirm sheet first (optional note, says what is sent, 5/day), then
  `suggest-budget` Edge Function → Claude Opus 5.5, adaptive thinking (always on for this
  model), `output_config.effort: "high"`, JSON schema output. Result stored in `S.aiAdvice`
  (synced, newest wins) and shown with summary + reasons. All model text is `esc()`-ed.
- **Use this budget**: confirm sheet, choose next or current budget month. The weekly rate
  is kept, so the total is scaled to the chosen month's 4 or 5 weeks. Writes `S.periods[id]`
  like the Edit sheet (and `monthlyBudget`/`sonyBudget`, so later months inherit).
- **Receipts**: all receipts (not just two months), grouped By week / By month / By shop
  (shop = this budget month). Each group is a `<details>` with its total vs budget; the
  newest group starts open.

### Budget suggester — one-time setup (Noah)

Uses the same `ANTHROPIC_API_KEY` secret as read-receipt; nothing new to paste anywhere.
(Done 2026-12-05 for v6.1. v6.2 changed the function - redeploy it after pushing.)
1. Run `supabase_v7_suggest.sql` (creates `shop_suggest_log`, RLS on, no policies).
2. Deploy: `supabase functions deploy suggest-budget --project-ref epaiazxcdcseijkhrncm`
   (Verify JWT stays on - the app sends the anon key as Bearer, same as read-receipt).
Cost: about $4 / $20 per million input/output tokens on Opus 5.5; one ask is a few thousand
input tokens plus thinking, so roughly $0.05–0.30. Max 5 asks per household per day.
Protection: CORS, share code must match a household, 5/day log, body ≤ 40 KB and rebuilt
field by field (unknown fields dropped, note ≤ 500 chars), answer schema + range checks
(sony ≤ total), upstream errors never echoed, the share code is never sent to Claude.

## Sync model (read before touching cloudPush / cloudPull / save)

- `mergeState()` merges `list`, `requests`, `planned` by id; `spend` by id (old v5 rows get
  a stable id `sp_<at>_<total>` via `spendId()`); `catalog` and `meals` by key with
  tombstones (`cat:<key>`, `meal:<id>`); `migrations` as a union.
- **Settings merge field by field** using `settings._ts`. Always write settings through
  `setSetting(k, v)`. (v5 took the whole settings object from whichever phone saved last,
  which could wipe Mum's budget.)
- **Aisles carry their own clock** (`aislesAt`, set by `aislesChanged()`).
- Boot **merges** the cloud copy instead of replacing local state (v5 replaced it, losing
  offline edits).
- Writes are `PATCH` on the existing row (v5 used an upsert, which needed the open INSERT
  policy). If the row is missing, the app calls `shop_create_household()` once.
- Polling: 5 s while anything is ticked, 20 s otherwise, plus on focus/visibility/online.
- `rerenderActive()` never redraws while a sheet is open or a field is focused; sheets look
  items up by id (`live()`, receipt `editId`) because a sync can swap `S` underneath them.

## Saved-items clean-up (runs once, `tidyCatalog()`)

Merged: 🍄 / 🍄(Shimeji) → Shimeji 🍄 · Magic salt 🧄 → Magic salt · 🍞 → Bread ·
All Bran → All Bran Flakes · 冷凍春巻 → Frozen spring rolls · 冷凍カレーコロッケ → Frozen 🍛コロッケ ·
タケノコ → Bamboo shoots · メンチ x2 → メンチ · 🥕🥕 → 🥕. Deleted: Hi, Mint.
Re-filed: 水切りネット → Household, Yakult/ピルクル → Dairy, kimchi/pickles → Tofu,
wakame/mochimugi/All Bran → Dry goods, mustard/甜麺醤/magic salt/udon soup → Seasonings,
Lunch pack → Bakery, シャウエッセン → Meat, かき揚げ/メンチ → Deli, bamboo shoots → Fruit & Veg.
Left alone on purpose: Chicken mince vs Chicken breast mince (different products).
(kimchi/pickles went to Dairy & chilled after the aisle merge below.)

## Aisle names (`simplifyAisles()`, runs once)

Noah found the names too specific. "Tofu & fishcake" is **merged into Dairy as
"Dairy & chilled"** (same part of the shop); tofu/natto/kimchi/pickles keywords now file
there, and any item still tagged `tofu` (e.g. from a phone on an old build) is remapped on
load. Renamed only if still the old default (a name chosen in Settings is kept):
Fish & seafood → Fish · Deli → Ready meals · Bakery → Bread · Dairy & eggs → Dairy & chilled ·
Dry goods → Rice & pasta · Seasonings → Sauces & spices · Produce → Fruit & Veg.
"Other" moved to the end of the aisle order.

## Supabase

- `supabase_v6_upgrade.sql`: drops the INSERT policy, adds `shop_create_household(p_key)`
  (security definer; format-checked; refuses past 10 rows), a ~3 MB size cap on `data`,
  and `shop_receipt_log` (RLS on, no policies). **Run it after both phones have opened v6**
  — an un-updated v5 phone saves with an upsert and would fail until it reloads.
- The anon key in `index.html` is public by design. The share code is the secret.

## Deployment

Commit on the Mac, push from the Mac (`cd ~/Claude/mum-shop && git push origin main`).
Pages rebuilds in about a minute; each phone picks up v6 the next time the app is opened
(network-first). Check Settings shows `Food Shopping · v6.2`.

## Testing

v6 was tested with a jsdom harness driving the real `index.html` (two fake phones, one
fake cloud row, fake receipt function): 98 checks covering the migration on a copy of the
live data, multi-add, meal picker + "for" labels, shopping flow, budget maths (short weeks,
month change, overspend), the 3.5 s save lock, AI and fallback receipt paths, field-level
settings merge, tombstones for items/meals/saved items/receipts, aisle-order merge, the
missing-row create path, and the masked share code, and the aisle merge/renames. The Edge Function had 13 checks with a
mocked database and API. Screens were checked at iPhone size in Chromium.

v6.1 (2026-12-05): Playwright drives the real index.html at iPhone size with the clock
fixed to 5 Dec 2026 in Asia/Tokyo: 40 checks (migration flags, week/month history,
2→3 scaling, suggestion maths for both the no-data and 5-week cases, chart, pot switch,
receipt groups, apply to next/current month, week flag toggle, Ask Claude confirm/cancel,
mocked function call and payload, HTML escaping, mergeState for weekFlags/aiAdvice).
`suggest-budget` had 11 checks with a mocked database and API.

## Known gaps / ideas
- Suggester has almost no data until a few normal weeks of receipts exist; it says so.

- Receipt reading needs the one-time setup above; until then the photo path says it
  couldn't read and asks her to type.
- Shop names are fixed in `DEFAULT_SHOPS` (+ "Other"); no Settings UI to edit them yet.
- `requests` ("Can you get this?") is unchanged from v5.
- Language is a synced setting, so switching one phone to 日本語 switches both.

---

### Share code & threat model (2026-08-23, still current)

The share code is the **only** thing protecting a household's row, so it must never
appear in `index.html` — that file is served publicly by GitHub Pages, and anything
in it is readable by anyone who opens the site.

- `newShareKey()` generates 20 chars from a 30-char ambiguity-free alphabet
  (`23456789ABCDEFGHJKMNPQRSTVWXYZ`, no `0/O/1/I/L`) via `crypto.getRandomValues`,
  rejection-sampled to avoid modulo bias — ~98 bits, formatted `XXXX-XXXX-XXXX-XXXX-XXXX`.
- **Rollout is manual by design:** one phone taps *Create a new code*, the code is
  displayed, and it is typed into the other phone by hand. It is deliberately never
  put in a link, a message, or a chat.
- `BURNED_KEYS` lists codes that shipped inside a public build. `shareKey()` returns
  `''` for any of them, so a device still holding one is treated as having no code:
  sync stays off, the pill reads `Sync off ▸`, and a rotation modal opens on boot.
  The join box refuses to accept a burned code.
- `normShareKey()` upper-cases and re-groups input, so a code typed in lowercase or
  without dashes still matches.
- Joining a code that already has a row **replaces this phone's list** with the shared
  one (confirmed first). (v6: joining a code with no row is refused; only *Create a new code* makes a row, via `shop_create_household()`.)
- Local data is never lost by rotating: localStorage is the source of truth and
  `save()` pushes it up under the new code.
- `<meta name="robots" content="noindex, nofollow">` keeps the site out of search results.

**Untrusted input.** Everything in the synced row comes from whoever holds the code,
so it is treated as hostile: `safePhoto()` accepts only
`data:image/(png|jpe?g|gif|webp);base64,…` under 8 MB and returns `''` for anything
else, and the result is `esc()`-ed before it reaches a `src`. Before 2026-08-23,
`r.photo` was interpolated raw into `src="${r.photo}"` in `renderRequests()` (both
branches) and `openPhoto()` — a write to the row could run script in Mum's app.
`esc()` now also escapes `'`, and the user-entered aisle emoji `c.em` is escaped.

---


## v5 — bug-fix pass (2026-08-23)

A full audit reproduced 12 bugs in a jsdom harness; all are fixed in this release.
Highest-impact first:

1. **Cross-phone data loss.** No polling outside a session + whole-state overwrite meant
   an item added on one phone was destroyed by the other's next save, silently. Fixed by
   the merge engine, tombstones, read-modify-write push, and always-on polling above.
2. **Checkout invented spending.** `finishShop()` logged `spent || est`, so checking out
   with nothing ticked recorded the *estimate* as real money — and since nothing was
   removed, it repeated on every press, inflating the month and shrinking next week's
   auto budget. Now only ticked items are recorded, and nothing at all if none were.
3. **"Add planned meals to list" added every meal ever planned.** It walked all of
   `S.plan`. Now restricted to the current week, and `S.plan` is pruned.
4. **`normalizeState()` never migrated anything.** `Object.assign(b, S)` aliased `b` to
   `S`, making the settings merge a self-assign — every new default was dropped (a
   missing `currency` rendered as `undefined500`). Now copies into a fresh object, and
   the ad-hoc `if (undefined)` workarounds are gone.
5. **Silent storage failures** and a useless `_bak` copy — see the sync notes above.
6. **Answered requests never purged** — see pruning above.
7. **Permission checks disagreed.** `renderRequests()` tested the literal name
   `ROLE === 'Mum'`; `canEditSchedule()` correctly tested the role. Renaming Mum removed
   her approve/reject panel, and a phone with no identity got it instead. Both now go
   through `memberRole()`, and an unidentified phone is prompted to pick a name.
8. **Quick shop permanently disabled aisle order.** The session now remembers
   `prevAisle` and restores it at checkout; a deliberate mid-shop toggle wins.
9. **Delete had no undo** despite ticking having one. `delItem()` now offers Undo.
10. **Polling re-rendered only the List tab** — see `rerenderActive()`.
11. **`sw.js`**: the offline fallback `caches.match(a) || caches.match(b)` compared two
    Promises (always truthy), so it never ran; `install` used atomic `addAll()` where one
    404 killed the whole offline cache; `CACHE` was never bumped so cache-first assets
    could never update; `icon-180.png` was not precached. All fixed, cache now
    `sourtomato-v5`.
12. **Renamed to Sour Tomato Girl** — title, header, tab title, manifest `name` /
    `short_name`, README, this document, and the icon script.

Also fixed: the v4 join flow said *"replaces this phone's list"* when it replaced the
entire state. It now says so plainly, snapshots local state to
`shopping_state_v1_prejoin` first, and Settings grows an **Undo the last join** button
while that snapshot exists.

**Not a bug (checked, recorded so it is not re-audited):** a stale id left in `catOrder`
does not render a duplicate "Other" heading — `renderList()` skips aisles with no items.

### Upgrading the installed PWA

`manifest.json` is cache-first, so the new name only reaches an installed phone after
the new service worker (`sourtomato-v5`) activates. The home-screen label is baked in at
install time on iOS — to see "Sour Tomato" there, delete the icon and re-add it from
Safari.
