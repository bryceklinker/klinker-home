# iOS App Design — Todo List (Increment 1 scope)

> **Related feature(s):** [`shared-todo-list.feature`](../features/shared-todo-list.feature), [`weekly-todo-set-management.feature`](../features/weekly-todo-set-management.feature), [`sign-in-and-access-control.feature`](../features/sign-in-and-access-control.feature) (logout wipe), [`member-identification.feature`](../features/member-identification.feature) (profile cache)

Native Swift + SwiftUI, iOS only. This document is implementation guidance
for whoever builds on the macOS machine — no code is written here.

## Suggested project layout
```
ios/FamilySync/
  FamilySyncApp.swift          # App entry point, session/auth state root
  Features/
    Todos/
      TodoListView.swift       # Combined weekly + ad-hoc list UI
      TodoRowView.swift
      AddTodoView.swift
      TodoListViewModel.swift  # @Observable, talks to TodoStore
  Domain/
    TodoItem.swift              # Pure model + merge logic (see below)
    WeeklyTemplate.swift
    TodoStore.swift             # Protocol: local persistence + reconciliation entry points
  Persistence/
    SwiftDataTodoStore.swift    # SwiftData implementation of TodoStore
  Sync/            (increment 5 — see sync-protocol-design.md)
  Auth/            (increment 3 — see auth-design.md)
FamilySyncTests/
  TodoReconciliationTests.swift # Pure-logic tests, no device/network needed
  WeeklyRolloverTests.swift
```
Keep `Domain/` free of SwiftData/UIKit imports — it's pure Swift logic
(the todo model + merge/rollover algorithms). That lets the hardest logic
(reconciliation, weekly rollover, conflict resolution) be unit tested fast
and in isolation, independent of SwiftData, networking, or the simulator.

## Data model

### TodoItem (the one thing that gets synced)
| Field              | Type      | Notes |
|---------------------|-----------|-------|
| `id`                | `UUID`    | See deterministic-ID rule below for weekly instances |
| `title`             | `String`  | |
| `kind`              | `enum { weekly, adhoc }` | |
| `weeklyTemplateId`  | `UUID?`   | set only when `kind == .weekly` |
| `weekIdentifier`    | `String?` | ISO week, e.g. `"2026-W50"`; set only when `kind == .weekly` |
| `isCompleted`       | `Bool`    | |
| `isDeleted`         | `Bool`    | tombstone — see "Deletion" below |
| `createdAt`         | `Date`    | |
| `updatedAt`         | `Date`    | logical clock for conflict resolution — see sync-protocol-design.md |
| `updatedByPeerId`   | `String`  | stable per-device id, used as a deterministic tiebreaker |

### WeeklyTemplate (the recurring definition, not an instance)
| Field              | Type     | Notes |
|--------------------|----------|-------|
| `id`               | `UUID`   | |
| `title`             | `String` | |
| `order`             | `Int`    | display ordering |
| `isActive`          | `Bool`   | paused — stops future weekly rollover without removing it from the management list or touching already-created instances |
| `isDeleted`         | `Bool`   | tombstone — permanently removed, same pattern as `TodoItem.isDeleted` below |
| `updatedAt`         | `Date`   | same conflict-resolution treatment as TodoItem |
| `updatedByPeerId`   | `String` | same conflict-resolution treatment as TodoItem |

## Maintaining the weekly template set
There is no admin/permission concept anywhere in this design — **any
signed-in family member can add, edit, pause, or remove items in the
recurring weekly set**, the same trust level they already have over ad-hoc
todos. `WeeklyTemplate` changes are family content like everything else, so
they sync over the exact same `publish`/`full_state` path as `TodoItem`
(see sync-protocol-design.md) and resolve with the identical
last-write-wins merge rule — no special-casing needed.

UI: a distinct "Manage Weekly Todos" screen, separate from the combined
list the user checks items off on day-to-day (that list only ever shows
*instances*, not templates). From it:
- **Add**: creates a new `WeeklyTemplate` (title + order, `isActive =
  true`) and immediately runs the rollover routine for just that template
  against the current week, so it shows up in the combined list right
  away rather than waiting for next week's boundary.
- **Edit title/order**: updates the template going forward only. A
  `TodoItem` instance snapshots its `title` at creation time (same as an
  ad-hoc item) rather than live-joining to the template — so renaming a
  template doesn't retroactively rewrite what a past or current week's
  instance displayed; the new title takes effect starting the next week a
  fresh instance is rolled over.
- **Pause** (`isActive = false`): stops future weeks from getting a new
  instance; does not touch any instance already created for the current
  or past weeks.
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
per-week *instance* ID below, a brand-new template has no natural key to
dedupe against). Nothing automatically merges them; whoever notices removes
the duplicate. This is the same category of offline-partition tradeoff
already accepted for message delivery in sync-protocol-design.md, not a new
problem.

## Weekly rollover — deterministic instance IDs
Every time the app becomes active (foreground, or a background sync pass),
it computes the current ISO week identifier and, for every active
`WeeklyTemplate`, ensures a `TodoItem` instance exists for that
`(templateId, weekIdentifier)` pair.

**Critical design point:** derive the instance's `id` deterministically from
`(templateId, weekIdentifier)` — e.g. a UUID v5/namespace-hash of the two
values concatenated — rather than a random UUID. Two family members' phones
independently rolling over the same week while both offline will then
generate items with the *same id*, so when they reconnect, reconciliation
naturally treats them as the same item (deduped by `id`, resolved by the
normal `updatedAt` merge) instead of creating duplicate todos for the same
week. This is the one place a naive implementation would silently create
visible duplicates for the user.

## Deletion (tombstones)
There is no server-side storage to "delete from," so a deletion is modeled
as a normal field update: set `isDeleted = true` and bump `updatedAt`, then
sync it like any other change. The UI filters `isDeleted == true` items out
of the visible list. Tombstones are cheap to keep indefinitely at this
scale (a handful of users, a todo list); don't build a garbage-collection
pass for increment 1 — revisit only if the local store noticeably grows.

## Known-member profile cache (local only)
A small local-only table, populated entirely from `profile` events over
the sync connection (see sync-protocol-design.md / auth-design.md "Member
profile resolution") — never fetched from the backend, since the backend
never holds names:

| Field         | Type     | Notes |
|---------------|----------|-------|
| `sub`         | `String` | matches `updatedByPeerId`/the sync protocol's `sub` |
| `displayName` | `String` | from the most recently received `profile` event for this `sub` |
| `isSelf`      | `Bool`   | true for this device's own entry, captured directly from Apple's credential on first sign-in rather than received over the wire |

Use this to resolve a `TodoItem.updatedByPeerId` (or any `sub`) to a name in
the UI ("Mom completed Groceries"); fall back to a generic placeholder for
any `sub` not yet in the cache. This table is wiped along with everything
else on logout (see below) — a fresh sign-in starts with an empty cache and
rebuilds it from `profile` events as peers are encountered again.

## Keychain / logout wipe
Store only the relay auth token (see auth-design.md) in Keychain — never
todo content in Keychain. On logout:
1. Delete the Keychain item(s) holding the relay token / Apple credential state.
2. Delete the entire local persistence store (drop the SwiftData/Core Data
   store file, not just its rows) so no residual todo content survives on
   disk.
3. Disconnect any open relay WebSocket connection immediately.
4. Return the app to the signed-out/login screen.

Treat this as one atomic "wipe" routine with its own test coverage — it's
a privacy-critical path, not an incidental cleanup.
