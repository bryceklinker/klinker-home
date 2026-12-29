# iOS App Design — Todo List (Increment 1 scope)

> **Related feature(s):** [`shared-todo-list.feature`](../features/shared-todo-list.feature), [`recurring-todo-set-management.feature`](../features/recurring-todo-set-management.feature), [`sign-in-and-access-control.feature`](../features/sign-in-and-access-control.feature) (sign-in gate, session expiry, logout wipe), [`member-identification.feature`](../features/member-identification.feature) (profile cache, avatar generation), [`todo-assignment.feature`](../features/todo-assignment.feature)

Native Swift + SwiftUI, iOS only. This document records the design of
the iOS app; increment 1 (local-only) is built, and Sign in with Apple
(issue #20) gates the list behind sign-in.

## Module boundaries
- **Domain** is pure Swift with no UI or persistence framework imports:
  the todo and recurring-template model, recurrence stepping, rollover,
  visibility and sort, deterministic instance ids, and the persistence
  protocol. All of its date math is in UTC.
- **App** is the composition root: it opens the store, wires the clock,
  device time zone and peer identity, runs rollover against the store, and
  refreshes at local midnight or on a time-zone change.
- **Features** hold the screens and their models, one area per feature:
  sign-in, the todo list, and managing recurring todos.
- **Persistence** maps Domain values to and from on-device storage; the
  mapping can fail and says so rather than crashing.
- **Auth** holds Sign in with Apple and the stored session (see
  auth-design.md).
- **Rendering** (later) rasterizes avatars; **Sync** (increment 5) talks to
  the relay (see sync-protocol-design.md).
- A fast unit suite covers Domain, Persistence, Features, App and Auth; a
  UI acceptance suite drives whole journeys with a fresh store per test and
  signs in through test auth (acceptance-testing-design.md).

Keeping Domain free of persistence and UI frameworks lets the hardest logic
(reconciliation, recurrence rollover, conflict resolution) be unit tested
fast and in isolation, independent of storage, networking, or the
simulator. The same split applies to avatar generation: deciding *what*
an avatar should look like (initials + color, from plain data) is a pure
Domain function and gets the same fast unit tests; actually *rasterizing*
that into image bytes needs the UI frameworks, so it lives in its own
Rendering layer instead — see "Default avatar generation" below.

## Data model

### Recurrence rule (how often, not a fixed "weekly")
A recurring template's cadence is **unit + interval**, not a hardcoded
week — weekly is just `{ unit: .week, interval: 1 }`, and it's the
default a new template gets unless the user picks something else:

| Field      | Type                                | Notes |
|------------|--------------------------------------|-------|
| `unit`     | `enum { day, week, month, year }`   | the kind of period |
| `interval` | `Int` (>= 1, default `1`)           | how many `unit`s between occurrences — e.g. `unit: .week, interval: 2` is bi-weekly; `unit: .month, interval: 1` is monthly; `unit: .year, interval: 1` is annually |

This deliberately stays this simple — unit + interval, not a full
iCalendar-RRULE-style engine (no "every 2nd Tuesday" or "the last weekday
of the month") — because nothing in `recurring-todo-set-management.feature`
asks for that, and the "least code that meets the criteria" principle
(`development-guidelines.md`) argues against building pattern-matching
machinery nobody's asked for yet.

### Todo item (the one thing that gets synced)
| Field                 | Type      | Notes |
|------------------------|-----------|-------|
| `id`                   | `UUID`    | See deterministic-ID rule below for recurring instances |
| `title`                | `String`  | |
| `kind`                 | `enum { recurring, adhoc }` | |
| `recurringTemplateId`  | `UUID?`   | set only when `kind == .recurring` |
| `periodIdentifier`     | `String?` | the period's start day, `yyyy-MM-dd` (see "Recurrence rollover" below); set only when `kind == .recurring` |
| `periodEnd`            | `Date?`   | date-only (see "Dates and time zones"): first day *after* this instance's period; the instance is visible while `today < periodEnd`. Set only when `kind == .recurring` |
| `assignedToSub`        | `String?` | the `sub` of whoever it's assigned to, or `nil` for unassigned. Must be a `sub` the device already knows about — see "Assigning todos to people" below |
| `isCompleted`          | `Bool`    | |
| `isDeleted`            | `Bool`    | tombstone — see "Deletion" below |
| `createdAt`            | `Date`    | |
| `updatedAt`            | `Date`    | logical clock for conflict resolution — see sync-protocol-design.md |
| `updatedByPeerId`      | `String`  | stable per-device id, used as a deterministic tiebreaker |

## Assigning todos to people
Either kind of todo (recurring instance or ad-hoc) can be assigned to
exactly one person, or left unassigned (`assignedToSub == nil`, the
default). The assignment picker's list of people **is the known-member
profile cache below** — you can only assign to someone whose `profile`
has actually been seen (which always includes yourself, since your own
profile is seeded on login — see "Default avatar generation" below), not
an arbitrary allowlist entry that's never signed in or connected.
`assignedToSub` is just another field on a todo item, so it syncs and
resolves conflicts via the exact same last-write-wins rule as everything
else (sync-protocol-design.md) — reassigning a todo is no different, in
protocol terms, from renaming it. Scope note: this only adds assignment
to individual todos; a recurring template itself has no "default
assignee" concept — each period's instance is assigned independently,
since nothing has asked for a template-level default yet (per
development-guidelines.md's "least code that meets the criteria," that's
not built speculatively).

### Recurring template (the recurring definition, not an instance)
| Field              | Type             | Notes |
|--------------------|------------------|-------|
| `id`               | `UUID`           | |
| `title`             | `String`         | |
| `order`             | `Int`            | display ordering |
| `recurrenceRule`    | recurrence rule (above) | defaults to weekly (`{ unit: .week, interval: 1 }`) unless the user chooses otherwise |
| `anchorDate`        | `Date`           | date-only (see "Dates and time zones"): the day periods are counted from — the creation day, or a start date the user picked (possibly in the future). Moved only when the recurrence rule changes (see "Change the recurrence interval" below); because the move is itself a synced field change, period computation stays deterministic across devices |
| `isReanchored`      | `Bool`           | set when a rule change moved `anchorDate` (an already-started template); synced. The UI shows "Next: <anchorDate>" for these and "Starts <anchorDate>" only for a future start date the user picked. Changing to the rule already set is a no-op |
| `isActive`          | `Bool`           | paused — stops future rollover without removing it from the management list or touching already-created instances |
| `isDeleted`         | `Bool`           | tombstone — permanently removed, same pattern as a todo item's `isDeleted` below |
| `updatedAt`         | `Date`           | same conflict-resolution treatment as a todo item |
| `updatedByPeerId`   | `String`         | same conflict-resolution treatment as a todo item |

## Maintaining the recurring template set
There is no admin/permission concept anywhere in this design — **any
signed-in family member can add, edit, pause, or remove items in the
recurring set, and choose or change each one's recurrence interval** —
the same trust level they already have over ad-hoc todos.
Recurring template changes are family content like everything else, so
they sync over the exact same `publish`/`full_state` path as todo items
(see sync-protocol-design.md) and resolve with the identical
last-write-wins merge rule — no special-casing needed, including for
`recurrenceRule` itself (it's just another field on the template).

UI: a distinct "Manage Recurring Todos" screen, separate from the
combined list the user checks items off on day-to-day (that list only
ever shows *instances*, not templates). From it:
- **Add**: creates a new recurring template (title + order,
  `recurrenceRule` defaulting to weekly unless the user picks a different
  unit/interval, `anchorDate` = today or the user's chosen start date,
  `isActive = true`) and immediately runs the rollover routine for just
  that template, so it shows up in the combined list right away (unless
  its start date is in the future) rather than waiting for the next period
  boundary.
- **Edit title/order**: updates the template going forward only. A
  todo instance snapshots its `title` at creation time (same as an
  ad-hoc item) rather than live-joining to the template — so renaming a
  template doesn't retroactively rewrite what a past or current period's
  instance displayed; the new title takes effect starting the next period
  a fresh instance is rolled over.
- **Change the recurrence interval**: updates `recurrenceRule` going
  forward only, same reasoning as a title edit — the current period's
  already-created instance is untouched. If `anchorDate <= today`, the same
  edit also moves `anchorDate` to the end of the current period under the
  *old* rule, so the new rule's first period starts exactly when the
  current one ends. If `anchorDate > today` (a future start date, or a
  second change before the first took effect), only `recurrenceRule`
  changes. Because every new period's identifier is its start day, and all
  past instances started before the new anchor, new instances can never
  collide with past ones.
- **Pause** (`isActive = false`): stops future periods from getting a new
  instance; does not touch any instance already created for the current
  or past periods.
- **Remove** (`isDeleted = true`, tombstone): disappears from the
  management screen for everyone once synced, and stops future rollover.
  Already-created instances are untouched and remain completable — they're
  independent records once rolled over, same reasoning as the title-edit
  case above.
- **Reorder**: just updates `order`; conflicting concurrent reorders
  resolve via the same whole-item last-write-wins rule as any other field
  change — not specially solved, and fine at family scale.

One inherent limitation, consistent with the rest of this design's
accepted tradeoffs: if two family members independently add what is
conceptually "the same" new template while both offline, they get two
separate templates (different random `id`s — unlike the deterministic
per-period *instance* ID below, a brand-new template has no natural key to
dedupe against). Nothing automatically merges them; whoever notices removes
the duplicate. This is the same category of offline-partition tradeoff
already accepted for message delivery in sync-protocol-design.md, not a new
problem.

## Dates and time zones
All dates/times are stored and transmitted in **UTC**; only the UI uses the
local time zone. Recurrence uses **date-only** values (`anchorDate`, period
starts, `periodEnd`): a calendar day stored as UTC midnight of that Y-M-D.
All Domain date math uses a Gregorian calendar pinned to UTC (POSIX
locale), never the device's current calendar. The app layer converts "now"
into the user's local calendar day and passes it into Domain as "today". Every device
therefore computes identical periods and IDs, and each resets at its own
local midnight.

## Recurrence rollover — deterministic instance IDs
Every time the app becomes active (foreground, local midnight via the
system's significant-time-change signal, or a background sync pass), and for
every active, non-deleted recurring template with `anchorDate <= today`, it
computes the template's **current period** `[start, end)` and ensures a
todo instance exists for `(templateId, start)`.

Periods start at `anchorDate + n × interval` units and are computed from the
anchor directly each time, never chained:
- `unit: .day` — every `interval` days
- `unit: .week` — every `7 × interval` days
- `unit: .month` — every `interval` calendar months (same day of month,
  clamped to the last day of shorter months)
- `unit: .year` — every `interval` calendar years

`periodIdentifier` is the period's start day formatted `yyyy-MM-dd`
(UTC/POSIX). The instance's `periodEnd` is the next period's start. Only
the current period is created; missed periods are not backfilled.

**Critical design point, unchanged from the original weekly-only
design:** derive the instance's `id` deterministically from `(templateId,
periodIdentifier)` — UUID v5 under a fixed, hard-coded namespace UUID, with
name = UTF-8 of the lowercased template id, then `|`, then the
period identifier — rather than a random UUID. The exact bytes matter:
every device must produce the same id. Two family members' phones
independently rolling over the same period while both offline will then
generate items with the *same id*, so when they reconnect, reconciliation
naturally treats them as the same item (deduped by `id`, resolved by the
normal `updatedAt` merge) instead of creating duplicate todos for the same
period. This is the one place a naive implementation would silently
create visible duplicates for the user — and it holds regardless of which
unit/interval a given template uses, since the deterministic-ID trick only
ever depends on `(templateId, periodIdentifier)`, not on what produced
that identifier.

## Deletion (tombstones)
There is no server-side storage to "delete from," so a deletion is modeled
as a normal field update: set `isDeleted = true` and bump `updatedAt`, then
sync it like any other change. The UI filters `isDeleted == true` items out
of the visible list. Tombstones are cheap to keep indefinitely at this
scale (a handful of users, a todo list); don't build a garbage-collection
pass for increment 1 — revisit only if the local store noticeably grows.

## Known-member profile cache (local only)
A small local-only table, populated entirely from `profile` events and
`full_state`'s `profiles` array over the sync connection (see
sync-protocol-design.md / auth-design.md "Member profile resolution") —
never fetched from the backend, since the backend never holds names or
pictures:

| Field              | Type      | Notes |
|---------------------|-----------|-------|
| `sub`               | `String`  | matches `updatedByPeerId`/the sync protocol's `sub` |
| `displayName`       | `String`  | from the most recently merged profile for this `sub` |
| avatar image        | bytes, optional | a small (128x128, JPEG) image, from the most recently merged profile; absent only until the very first profile for this `sub` arrives |
| `updatedAt`         | `Date`    | the profile merge rule's own clock (sync-protocol-design.md) — not the same as a todo item's `updatedAt`, just the same *kind* of field |
| `isSelf`            | `Bool`    | **local-only, never synced** — true only for the signed-in person's entry. Every sign-in and every session check (launch, return from the background, re-verification) marks the session's `sub` as self and clears the flag on every other entry, so it follows the current session even after several people have signed in on this device or the entry first arrived from a peer. Marking changes no other field, including `updatedAt`. |
| `isCustomAvatar`    | `Bool`    | **local-only, never synced** — true once this device's own user has uploaded a real photo, so a later display-name change (e.g. recovered from a peer) doesn't silently regenerate and overwrite it. Meaningless/unused for any `sub` other than your own. |

Use this to resolve a todo item's `updatedByPeerId`/`assignedToSub` (or any
`sub`) to a name and picture in the UI ("Mom completed Groceries," an
assignment picker listing known members with their avatars); fall back to
a generic placeholder for any `sub` not yet in the cache. This table is
wiped along with everything else on logout (see below) — a fresh sign-in
starts with an empty cache and rebuilds it from `profile` events/
`full_state` as peers (including, if needed, your own past self — see
sync-protocol-design.md's "Recovering your own profile after a re-login")
are encountered again.

## Default avatar generation (on-device, per the feature request)
This hooks into "Connection lifecycle" step 5 in sync-protocol-design.md
— every login publishes a `profile` event unconditionally, and
generating a default avatar (when one isn't already known) is what makes
sure that publish always has something to send:

1. First, let step 4's `full_state` merge run its course (it may recover
   an existing name/avatar for this `sub` from a peer — see "Recovering
   your own profile after a re-login," sync-protocol-design.md).
2. **Only if still no avatar is known locally for this `sub` after
   that**, generate the default:
   - **Plan the avatar (pure Domain logic, unit-tested)**: given whatever
     `displayName` is now known and the `sub`, compute the initials
     (first letter of the first word and first letter of the last word,
     uppercased; a single word → just its first letter) and a
     background-color index deterministically from a hash of `sub` (so
     the same person always gets the same color on every device, zero
     coordination needed — the same pattern already used for the
     deterministic instance IDs above). If no `displayName` is known at
     all yet (the one genuinely unresolved edge case — see
     sync-protocol-design.md), fall back to the first letter of the
     allowlisted email as a last resort, and regenerate properly once a
     real name resolves.
   - **Render it (Rendering layer, not unit-tested the same way)**: draw
     that initials-and-color plan as a filled shape with centered text,
     rasterize it on-device at a fixed 128x128 pixel output, and compress
     to JPEG — this is genuinely on-device
     generation, not a server-rendered image, per the feature request.
   - Store the result locally, with `isCustomAvatar = false`.
3. **Either way** — just-generated, just-recovered, or already stored
   from a session that was never logged out — step 5's publish always
   goes out carrying whatever is now locally known. If an avatar was
   *already* stored locally before this login even started (the device
   was never wiped), nothing in steps 1–2 changes it; it still gets
   published again in step 3, exactly as-is, so any peer who missed it
   before can resync.

**Changing to a custom picture** later: the user picks/crops a photo,
it's resized/compressed to the same 128x128 JPEG target (see
sync-protocol-design.md's "Avatar payload size"), stored locally, synced
via the same `profile` event, and `isCustomAvatar` is set to `true` —
which is what stops step 2 above from ever silently regenerating over it
if the display name changes later.

## Sign-in and session states
The rules (what gates what, and why) live in auth-design.md's "Session
expiry and re-verification"; the design and UI states live in
2026-12-23-ios-sign-in-design.md. In short, the app is in one of three
states:
- **Signed out** (with an optional message): no stored session, or a 403
  forced a sign-out. The sign-in screen shows; no todo data is visible.
- **Needs verification** (with an optional message): a stored session
  whose token has expired, found before the first frame or on becoming
  active after a real trip to the background (not on every activation,
  because the Apple sheet itself makes the app briefly inactive). The
  verify screen shows; the list is never shown until Apple's sign-in sheet
  and `POST /auth/sign-in` succeed.
- **Signed in**: an unexpired session; the list shows as before.

The gate decision comes synchronously from the Keychain at launch, so
there's no loading state. There are no timers: a token that expires while
the list is open changes nothing on screen.

**Gating changes.** Every *user* mutation awaits verification at the single
point where every change passes through the screen models, before the
store is touched. A valid token returns `true`
immediately; an expired one runs Apple's sign-in sheet and `POST /auth/sign-in`. A
cancel or network failure returns `false` before anything changes, so
nothing needs rolling back. Concurrent calls share one in-flight
verification (one Apple sheet for two quick changes). Rollover is system work and is
not gated. Gating sits in the models rather than the views so it's one
check, unit-tested, instead of about ten scattered call sites only
acceptance tests could cover.

## Keychain / logout wipe
The Keychain holds the session record (relay token, its expiry, `sub`)
and the name Apple shares on first sign-in (see auth-design.md),
accessible only after first unlock and only on this device. Never todo content in
Keychain. A 403 on re-verification clears this record and returns to
sign-in, but it leaves local data on disk, hidden behind sign-in, until
logout (#21) adds the wipe below. On logout:
1. Delete the Keychain session record and captured name (and any Apple credential state).
2. Delete the entire local persistence store (the whole store, not just
   its rows) so no residual todo content survives on
   disk.
3. Disconnect any open relay WebSocket connection immediately.
4. Return the app to the signed-out/login screen.

Treat this as one atomic "wipe" routine with its own test coverage — it's
a privacy-critical path, not an incidental cleanup.
