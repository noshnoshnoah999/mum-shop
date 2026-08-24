# Sour Tomato Girl — Handoff Document

*Last updated: 2026-08-23 · v5*

*(Renamed from "Supermarket Shopping" in v5. Same repo, same URL.)*

---

## What this app is

A PWA (Progressive Web App) built for Noah's mum to manage a shared family supermarket list. Noah (on his iPhone) can add items and send family requests with photos. Mum (on her iPhone) sees everything in real time and can tick off items as she shops. State is shared via Supabase, with a local-first fallback.

**Live URL:** `https://noshnoshnoah999.github.io/mum-shop/`

---

## Tech stack

| Layer | Detail |
|---|---|
| Frontend | Vanilla JS + HTML + CSS, **single file** (`index.html`) — no build step, no framework |
| Hosting | GitHub Pages (`noshnoshnoah999/mum-shop` repo) |
| Sync | Supabase REST API (shared project `epaiazxcdcseijkhrncm`, table `shop_data`) |
| Offline | Service worker (`sw.js`) — network-first for HTML/JS, cache fallback |
| State | `localStorage('shopping_state_v1')` as primary store; Supabase as cloud mirror |
| Identity | `localStorage('shop_role')` — per-device, not synced (`'primary'` = Mum, `'secondary'` = Noah) |
| Access control | Household **share code** — generated per household, never in source. See *Share code & threat model* below. |

Architecture deliberately mirrors **Nudge** (same repo, same Supabase project). No npm, no bundler.

---

## File map

```
mum-shop/
├── index.html          ← entire app (CSS + HTML + JS, ~1500 lines)
├── manifest.json       ← PWA manifest (name, icons, theme colour)
├── sw.js               ← service worker (network-first, cache fallback)
├── make_icons.py       ← regenerates PNG icons (requires Pillow)
├── supabase_setup.sql  ← run once in Supabase SQL editor to create shop_data table
├── icon-*.png          ← generated icons (192, 512, maskable-512, 180, 1024)
└── HANDOFF.md          ← this file
```

---

## State shape (`S`)

```js
{
  list: [],          // active shopping items
  catalog: {},       // name → {name, cat, price, unit, count} — price memory
  meals: {},         // id → {name, ings:[]} — saved meal recipes
  plan: {},          // "YYYY-Www-1..7" → {meal:id, items:[]}
  overrides: {},     // norm(name) → category id — manual category corrections
  cats: [],          // array of category objects (order = aisle order)
  catOrder: [],      // legacy ordering array
  requests: [],      // family photo requests [{id, from, name, photo, status, note}]
  spend: [],         // checkout history [{at, total, type}] — used for the budget graph
  tombs: {},         // id → deletedAt — tombstones so a merge cannot resurrect a deleted item
  session: null,     // current checkout session id
  schedule: {        // Noah's obento/return-time/status weekly schedule for Mum
    template: {},    // Mon..Sun → {status:[], bento:bool, homeTime:'HH:MM'} — repeats every week
    weeks: {}         // weekKey() → {Mon:{...override...}, ...} — per-day overrides for one specific week only
  },
  settings: {
    aisle: true,          // toggle: sort list by aisle
    lang: 'en',           // 'en' | 'ja'
    currency: '¥',
    store: 'ヤオコー新浦安店',
    shareKey: '',         // Supabase row key — generated per household, typed into phone 2. '' = no cloud sync
    monthlyBudget: 0,
    weekBudget: null,     // {week:'YYYY-MM-DD'(Mon), amount} manual override for THIS week, else null=auto
    members: [{name:'Mum',role:'primary'},{name:'Noah',role:'secondary'}]
  },
  updatedAt: 0       // epoch ms — used for last-write-wins merge
}
```

---

## Tabs

| Tab | View id | What it does |
|---|---|---|
| List 🛒 | `#view-list` | Main shopping list + add bar + family requests + checkout |
| Plan 📅 | `#view-plan` | Weekly meal planner + monthly budget tracker |
| Meals 🍳 | `#view-meals` | Saved meal recipes library |
| Schedule 📋 | `#view-sched` | Noah's weekly obento/return-time/status schedule for Mum (2026-07-07) |
| Settings ⚙️ | `#view-set` | Language, store, currency, budget, aisle order, price list, sync |

---

## Key features

### Shopping list
- Items grouped by aisle with a colour stripe on the left edge
- Ticking off an item with **no saved price** opens a modal: *"How much was it?"* — saves the price to `S.catalog` so it pre-fills next time. Skip skips; Enter triggers save.
- Ticking off an item **with a saved price** ticks off instantly (slide-out animation)
- Undo button appears for ~5 s after a tick
- "Frequently bought" chip shows catalog items not on the current list
- Aisle-order toggle sorts items by `catOrder` sequence

### Category / aisle system
- 14 built-in aisles (`produce`, `fish`, `meat`, `deli`, `bakery`, `tofu`, `dairy`, `grocery`, `seasoning`, `snacks`, `drinks`, `frozen`, `household`, `other`)
- `categorize(name)` checks in priority order:
  1. `S.overrides[norm(name)]` — manual corrections (permanent, never overwritten)
  2. `EMOJI_CAT` — 90+ emoji → category mappings (e.g. 🍆 → produce)
  3. `RULES` — bilingual keyword substring matching
  4. Falls back to `'other'`
- On state load, `normalizeState()` re-files any `cat==='other'` items that can now be placed (without touching manual overrides)
- Card CSS has `overflow:hidden` so the absolutely-positioned colour stripe clips to rounded corners

### Price memory
- `S.catalog[norm(name)]` stores the last known price and unit
- `priceOf(it)` resolves: item's own price → catalog price → 0
- `setPrice(it, val)` updates both `it.price` and `S.catalog`
- Prices shown inline, tappable to edit

### Family requests (Noah → Mum)
- Noah sends a photo request via camera or file picker; stored in `S.requests` as base64
- Mum sees pending requests above the list; tapping a photo opens a full-size lightbox
- Mum can approve (adds to list) or reject (with optional note)
- Noah sees his sent requests with live status (pending / ✓ approved / ✗ rejected + Mum's note)
- Noah's "My requests" card has a **Clear** button that removes only his own requests
- Request photos stored as base64 in Supabase — no separate file storage needed

### Budget tracker (Plan tab)
- Monthly budget set in Settings
- `S.spend` array accumulates totals from each checkout session
- "Clear spend history" button available if `S.spend` is non-empty
- Bar chart shows spend vs budget; goes red when over

### Weekly food budget (2026-07-04)
- `monthInfo()` returns `autoWeek` = (monthly budget − month's checked-out spend) ÷ weeks left, plus `weekBudget` (the value actually shown), `weekManual` (bool), and `weeksLeft`.
- **Manual override:** `S.settings.weekBudget = {week, amount}` where `week` is `weekKey()` (the Monday of the week, ISO date). `monthInfo()` uses the override only when `ov.week === weekKey()`, so it **auto-reverts the following week** back to `autoWeek`. Monthly totals are never affected by the override (they stay checkout-driven) — so the month self-balances off actual spend.
- **List tab:** `renderWeekBudget()` renders a "This week's budget" card in `#weekBudgetZone` with an Edit button (`editWeekBudgetPrompt` → number input + "Reset to auto"). The card is **hidden while a shop session is active** (`S.session.active`) and returns after checkout. The Plan tab's weekly metric reads the same `mi.weekBudget`, so both stay consistent.
- `weekKey(dt?)` helper: Monday-of-week ISO date string; self-contained (doesn't depend on `iso()`).

### Meal planner (Plan tab)
- Days Mon–Sun; each day can have a saved meal assigned
- "Add planned meals to list" button collects all ingredients and bulk-adds to `S.list`

### Schedule tab (2026-07-07)
Lets Noah tell Mum his weekly pattern (bento days, return time, school/study/work status) so she can plan meals and shopping.
- **Data:** `S.schedule.template` (Mon..Sun defaults) + `S.schedule.weeks[weekKey()]` (per-week overrides). `scheduleDayFor(wk, day)` resolves override-first, falls back to template. Reuses the existing `weekKey()` helper (Monday-of-week ISO date) from the budget feature, so overrides auto-scope to "this specific week" the same way the budget override does.
- **Per-day fields:** `status` (array — multi-select of `School` / `Study at home` / `Work`, a day can have more than one), `bento` (bool), `homeTime` (string `'HH:MM'` or `''` if unset).
- **Permissions:** `canEditSchedule()` checks whether the current device's `ROLE` (a member *name*, e.g. `'Noah'`) matches a member in `S.settings.members` with `role==='secondary'`. Only that device gets edit buttons ("Edit this day", "Reset to usual template"). Any other role — including unknown/未設定 — renders read-only. This is a safer default than the existing `isPrimary` check in `renderRequests()` (which defaults *unset* role to primary); schedule editing defaults unset/unknown to **no edit rights**.
- **UI:** two card lists — "Weekly template" (the repeating pattern, editable by Noah) and "This week" (template + any overrides, today's card highlighted via the existing `.day.today` style, overridden days get a "CHANGED" tag). Editing opens a modal (`openScheduleEdit`) with tappable status chips, a bento toggle switch, and a time input.
- **Migration:** `normalizeState()` adds `S.schedule` with defaults if missing entirely, and defensively coerces malformed template/override entries (non-array `status`, non-boolean `bento`, junk day keys) rather than trusting old/foreign synced state.
- **English only** — not yet wired into the `I18N`/`data-t` system. If Mum's phone is set to Japanese, this tab's labels stay in English (was an explicit scope decision, not an oversight).
- Tested locally via jsdom (no headless Chrome available in this sandbox) — data model, migration safety, override-resolution, edit-permission gating, and the full modal save/reset flow all verified with zero runtime JS errors before commit.

### Sync
- `save()` → writes to localStorage + queues a `cloudPush()` (600 ms debounce). A failed
  write is no longer swallowed: it sheds old request photos, retries once, and toasts if
  it still cannot save. The old `_bak` second copy is gone — it doubled storage use and
  `loadLocal()` never read it.
- `cloudPush()` is **read-modify-write**: it pulls the row, merges, then writes. Both it
  and `cloudPull()` no-op unless `canSync()`.
- **Polling runs whenever the app is open** — 5 s during a shop session, 20 s otherwise
  (`pollDelay()`) — plus a `syncNow()` on `visibilitychange`, `focus` and `online`, which
  is what actually matters on iOS. Before v5 it ran *only* during a session, so an item
  added at home was never pulled before the next save overwrote it.
- **Merging, not last-write-wins.** `mergeState()` takes scalars and settings from the
  newer side, but merges the collections either person can add to independently:
  `list` and `requests` by item `id`, `catalog` / `meals` / `overrides` / `plan` by key,
  and `spend` by `at:total` so the same checkout is never double-counted. `S.tombs`
  records deletions so the other phone's stale copy cannot resurrect them; tombstones
  expire after 14 days. `sameState()` compares ignoring `updatedAt`, which is what stops
  two phones ping-ponging pushes forever.
- `rerenderActive()` re-renders whichever tab is open after a merge — but bails if a
  modal is open or an input is focused, so it never yanks the screen out from under you.
- Sync pill in header: `Synced` / `Saving…` / `Offline` / **`Sync off ▸`** (no usable code — tap it to open setup)

### Pruning (`pruneState()`, runs inside `normalizeState()`)

Nothing used to be cleaned up, so state grew forever — in localStorage *and* in every
cloud push. Now: plan days older than 14 days, answered requests older than 7 days
(photos dropped after 1 day, hard cap 50), schedule week-overrides older than 3 weeks,
spend older than a year, tombstones older than 14 days.

### Share code & threat model (2026-08-23)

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
  one (confirmed first). Joining an unused code seeds a new row from local state.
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

## Theme (mocha / brown)

CSS variables in `:root`:

```css
--bg: #e8d9c8;          /* warm tan background */
--card: #f5ede0;        /* warm cream card surface */
--ink: #2c2218;         /* dark brown text */
--muted: #8a7a6a;       /* mid-brown secondary text */
--line: #d5c4ae;        /* warm dividers */
--accent: #7a5640;      /* brand mocha brown */
--accent-d: #5a3d2b;    /* darker mocha */
--accent-soft: #ddc9b0; /* mocha tint */
--coral: #c4622f;       /* warning / delete */
--warn: #f2e2d0;        /* warning background */
--gold: #bb8a1e;        /* price highlights */
```

Icons regenerated with `python3 make_icons.py` (requires `pip install Pillow`).

---

## Supabase setup

The `shop_data` table must exist in project `epaiazxcdcseijkhrncm`. Run `supabase_setup.sql` once in the Supabase SQL editor if the table doesn't exist. This is required for cross-device sync. Without it the app works locally on one device only.

Schema:
```sql
CREATE TABLE shop_data (
  user_key  text PRIMARY KEY,
  data      jsonb NOT NULL,
  updated_at timestamptz DEFAULT now()
);
-- RLS: allow anon read/write for matching user_key
```

The anon key is baked into `index.html` — that is by design, it is a public
identifier, not a secret. RLS is the real access control and it requires the caller
to send a matching `x-shop-key` header, so knowing the anon key alone gets you
nothing. The share code **is** the password, which is exactly why it is no longer in
this repo. `supabase_rotate_cleanup.sql` deletes the old published-code row; run it
once after both phones are on the new code.

---

## Deployment

```bash
# Any change — just push to main:
git add index.html          # (or manifest.json, icons, etc.)
git commit -m "..."
git push
# GitHub Pages deploys automatically in ~1 min
```

The service worker caches the app shell. Users must pull-to-refresh or force-reload once to pick up a new version.

---

## Pending / known gaps

| Item | Notes |
|---|---|
| **Supabase table setup** | Must run `supabase_setup.sql` if starting fresh. Without it, sync returns 404. |
| **Base64 photo storage** | Request photos are base64 inside the same JSON blob. `pruneState()` now drops them a day after a request is answered and caps requests at 50, so they no longer accumulate without bound. |
| **RLS insert policy is open** | `supabase_setup.sql`'s insert policy checks `user_key = x-shop-key` — the caller controls both sides, so anyone with the public anon key can create arbitrary rows. Cannot read or write a real household row without its code, but it is a free-tier storage-exhaustion vector. Fix is to drop the anon insert policy and create rows by hand when rotating. **Not done yet.** |
| **No auth** | Access control is share-code only — no accounts. Acceptable for a family app *provided the code stays off the internet*. Anyone holding it has full read/write on the row. |
| **Manual code entry** | Rotating means typing ~24 characters into the second phone. Deliberate: a join link would put the code in a messaging app. |
| **iOS PWA install** | Must use Safari → Share → Add to Home Screen. Chrome on iOS won't install PWAs. |

---

## Architecture notes

- **Single file** is intentional — matches Nudge's pattern. Easy to deploy, easy to read end-to-end.
- `normalizeState()` runs on every load and is the migration layer — add new fields with defaults there.
- `renderList()` is the main render function; it calls `renderRequests()`, `renderSessions()`, `renderDone()` etc.
- Modal system: `openModal(html, setup, center)` + `closeModal()` — one modal at a time, stacked in `#modalRoot`.
- i18n: `I18N` object + `T(key)` function + `data-t` attributes on static HTML elements. Language toggled in Settings.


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
