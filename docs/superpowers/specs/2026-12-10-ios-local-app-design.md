# Family Sync iOS — Increment 1: Local-Only App (Design)

> Builds step 1 of `docs/implementation/implementation-guidance.md`'s build
> order. Realizes the local, single-device parts of
> `docs/features/shared-todo-list.feature` and
> `docs/features/recurring-todo-set-management.feature`. Everything in
> `docs/implementation/ios-app-design.md` and
> `docs/implementation/development-guidelines.md` applies unless this doc
> says otherwise.

## Intent
Get the foundation every later increment syncs on top of — the data model,
recurrence rollover, and the day-to-day todo UI — working on one phone,
unit-tested, and runnable on Bryce's actual iPhone. No login, no network.

## Goals
- An Xcode project for **Family Sync** that builds, tests, and installs on
  a physical iPhone.
- The combined todo list, a per-item detail/edit screen, add-todo, and a
  "Manage Recurring Todos" screen, all persisted locally.
- The pure `Domain/` logic (recurrence rule, period math, rollover with
  deterministic instance IDs) covered by fast unit tests, written test-first.
- `scripts/verify.sh` with its iOS half working, plus SwiftLint/SwiftFormat
  configured to the thresholds in `development-guidelines.md`.

## Non-goals (later increments)
Sign in with Apple, allowlist, relay/sync, the merge rule's runtime use,
member profiles/avatars, todo assignment, logout wipe, backend, Pulumi,
GitHub Actions, OpenTelemetry. Data entered in
this increment is disposable: **no SwiftData schema versioning or
migrations** — later increments may require deleting and reinstalling.

## Anti-goals
- Anything in `Domain/` importing SwiftUI, SwiftData, or UIKit.
- A recurring todo silently duplicating (same template, same period → two
  rows).
- Editing a recurring todo retroactively changing the current or any past
  period's instance — changes apply going forward.
- Any date/time stored or transmitted in a local time zone.

## Decided by Bryce
- **Scope:** local app first; data from this increment need not survive.
- **Platform:** minimum deployment target **iOS 26** (built with Xcode 27's
  SDK; this Mac has the iOS 26.4 simulator).
- **Identity/signing:** bundle ID `com.klinker.familysync`, Development
  Team `8WPTB2Y46J`, automatic signing, so it runs on his phone.
  Display name **"Family Sync"**.
- **Tooling:** install SwiftLint and SwiftFormat via Homebrew; write the iOS
  parts of `scripts/verify.sh` now.
- **List:** recurring and one-off todos **mixed together** in one list
  (no sections). Each row shows the **title** and its **schedule type**.
- **Detail screen:** tapping a row opens a detail screen that shows more
  detail (including the **next occurrence** for recurring todos) and
  allows **editing**.
- **Both** editing-from-detail and a separate Manage Recurring Todos screen.
- **Period anchoring:** periods count from the day the recurring todo was
  created — or from a **start date** the user sets, if they set one. A week
  is 7 days from that date; a month is the same day of the next month
  (likewise for years; days are N×1 day).
- **Interval changes** get new instance IDs and never touch past todos.
- **UTC everywhere:** all dates/times are stored and transmitted in UTC.
  Only the UI converts to the local time zone, for display and for
  interpreting what the user picks.

## How it's built (Claude's calls — check these)
- **Project generation:** XcodeGen (`source/frontend/project.yml`); the generated
  `.xcodeproj` is gitignored. Layout per `ios-app-design.md`'s "Suggested
  project layout" under `source/frontend/`.
- **Persistence:** SwiftData, behind the `TodoStore` protocol. SwiftData
  `@Model` classes live only in `Persistence/` and map to/from the plain
  `Domain` structs.
- **Tests — no code without tests (Bryce, non-negotiable):**
  - Swift Testing for `Domain/` (the bulk), for in-memory SwiftData store
    tests, and for the `@Observable` feature models.
  - An XCUITest **acceptance suite** (`FamilySyncAcceptanceTests`), written
    first and seen failing, driving the real app binary in the simulator
    against the real on-disk SwiftData store. This is layer 2 of
    `acceptance-testing-design.md`, minus sign-in, which doesn't exist yet.
    Each test launches with its own fresh store file via the
    `FAMILYSYNC_STORE_URL` launch environment variable: configuration, not
    an in-process double.
  - Flows that need time to pass (period reset, future start becoming
    active) can't be driven end-to-end without faking the clock inside the
    app. They're proven at the model level instead.
  - Ops glue (`project.yml`, `verify.sh`, lint configs) is proven by
    running it, per craft-ops.
- **Merge rule deferred:** nothing calls it until sync (increment 5), so per
  "least code," it's not built now.
- **`updatedByPeerId`:** a random UUID generated once per install, stored in
  `UserDefaults`.
- **Commit order:** this spec and the `ios-app-design.md` update below are
  Lane 1 (straight to `main`, first). All code/config/scripts go on a branch
  + PR (Lane 2 per `CONTRIBUTING.md`).

### Time handling (follows from "UTC everywhere")
Recurring schedules are **calendar dates, not instants**. That keeps all
storage in UTC, makes the period math identical on every device, and lets
each phone reset at its own local midnight.

- **Date-only values.** `anchorDate`, a period's start, and `periodEnd` are
  calendar days, each stored as the `Date` at **00:00:00Z (UTC midnight) of
  that Y-M-D** — whole seconds by construction. A `Domain` helper builds
  them only from (year, month, day), so they can never carry a time of
  day.
- **All Domain date math** uses one Gregorian `Calendar` pinned to
  `TimeZone(identifier: "UTC")` with `Locale(identifier: "en_US_POSIX")`,
  never `Calendar.current`.
- **"Today" comes from the UI layer.** The app layer turns `Date.now` into
  the user's *local* calendar day and passes it into `Domain` as that Y-M-D's
  UTC-midnight `Date`. That's the only place the local time zone touches
  scheduling. Likewise a start date picked in the UI becomes the picked
  Y-M-D at UTC midnight (not local midnight as an instant), so a Mar 1
  start is Mar 1 everywhere, including in zones ahead of UTC.
- **Stepping:** periods start at `anchor + n × interval` units (days; weeks
  = 7 days; calendar months; calendar years), each computed from the anchor
  directly, never chained. A Jan 31 anchor therefore gives Feb 28, Mar 31,
  Apr 30…: Foundation's `date(byAdding:)` clamps to the month's last day.
- **Instants** (`createdAt`, `updatedAt`) are ordinary `Date`s, stored as-is
  and shown in local time by the UI. Their wire format is pinned in the sync
  increment and isn't needed now.
- Because periods are dates, there's no DST drift. Resets happen at local
  midnight on each device, when `significantTimeChangeNotification` fires,
  so no extra timer is needed.

### Deterministic instance IDs (exact bytes)
Every device must produce the same bytes, so:
- `periodIdentifier` = the period's start day formatted `yyyy-MM-dd` with a
  `DateFormatter` using the UTC/POSIX calendar above (e.g. `2026-12-17`).
- Instance `id` = UUID v5 (SHA-1, RFC 9562) with a fixed namespace UUID
  constant (builder picks and hard-codes it once), name =
  UTF-8 bytes of `templateId.uuidString.lowercased() + "|" +
  periodIdentifier`.
- Unit tests pin at least one literal expected UUID so an accidental
  format change fails loudly.

### Design correction to `ios-app-design.md` (flagged)
As written, the design keeps `anchorDate` fixed forever and uses the
stringified period index as `periodIdentifier`. That breaks on interval
changes: a weekly template anchored 10 weeks ago is at index `"10"`. Switch
it to monthly and the index becomes `"2"`, whose deterministic ID
**collides with the old weekly period-2 instance**. The current period's
instance is also replaced immediately instead of being left alone.

Fix used here (matches Bryce's "new IDs, never touch past todos"):
1. `periodIdentifier` is the **period's start day** (format above). The
   instance `id` stays `uuidV5(templateId, periodIdentifier)`. All past
   instances start before the new anchor, so none can collide.
2. `TodoItem` gains `periodEnd: Date?` (recurring only, date-only), so
   visibility is self-contained: a recurring instance is shown while
   `today < periodEnd`.
3. Changing a template's `recurrenceRule`:
   - if `anchorDate <= today`: also set `anchorDate` to the **end of the
     current period under the old rule**. The new schedule's first period
     starts there.
   - if `anchorDate > today` (a future start date, or a second interval
     change before the first one took effect): change **only**
     `recurrenceRule`. `anchorDate` stays put.
   Both cases get unit tests. Until `today` reaches `anchorDate`, rollover
   creates nothing new for that template. All changed fields are written
   in the same edit, so every device computes the same thing.
   - Changing to the rule the template already has is a no-op (no
     re-anchor, no new edit stamp).
   - A re-anchor also sets `isReanchored = true` on the template (a synced
     field). Manage shows "Next: <anchorDate>" for a re-anchored template
     and "Starts <anchorDate>" only for a future start date the user picked.
     Switching away and back (monthly → weekly → monthly) keeps the new
     anchor; it does not restore the original start (decided 2026-12-15).

`ios-app-design.md` is updated to match in the same commit as this spec.

## Behavior

### Main list
- One list, mixed. Shows every non-deleted ad-hoc todo, plus every
  non-deleted recurring instance whose period hasn't ended.
- Row: completion checkbox (tap toggles), title, schedule label —
  "One-off", "Daily", "Weekly", "Monthly", "Yearly", or "Every N
  days/weeks/months/years". Completed rows show a checkmark and a dimmed,
  struck-through title.
- Sort: incomplete before completed; within each group, oldest `createdAt`
  first.
- Swipe-to-delete on one-off rows only (tombstone). Removing a recurring
  todo is done from its detail screen.
- Toolbar: "+" (add) and a button to open Manage Recurring Todos.
- Empty state: a short "No todos yet" message.

### Add
One sheet: title (required, trimmed, non-empty) and a schedule control
defaulting to **One-off**. Choosing "Repeats" reveals unit
(day/week/month/year, default **week**), interval (stepper, ≥1, default 1),
and an optional **start date** (date picker, default today, may be in the
future).
- One-off → creates a `TodoItem(kind: .adhoc)`.
- Repeats → creates a `RecurringTemplate` (`anchorDate` = the picked start
  day as a date-only value; `order` = last + 1; `isActive = true`) and
  immediately runs rollover for it. A future start date means it shows on
  the Manage screen as "Starts <date>" and not on the main list until then.

### Detail screen
- **One-off:** title (editable), done toggle, created date, Delete.
- **Recurring instance:** title, done toggle (this period), schedule, the
  current period's date range, **next occurrence** (= this period's
  `periodEnd`, or "Paused"/"Removed" if the template is inactive/deleted),
  and editors for the **template**: title, unit + interval, Pause/Resume,
  Remove from recurring set (with confirmation). Footnote under the title
  and schedule editors: "Changes apply starting next period."
- If the template was removed, its editors are hidden; the instance stays
  completable until its period ends.
- All dates displayed in the local time zone.

### Manage Recurring Todos
- Lists every non-deleted template, including paused ones (marked
  "Paused") and future-start ones ("Starts <date>"). This is the only way
  back to a paused template once its last instance's period ends.
- Drag to reorder (updates `order`), "+" to add (same add sheet, preset to
  Repeats/weekly), tap → a template editor with the same controls as the
  recurring detail screen's template section, plus next occurrence.
- Start date is set at creation only; it isn't editable afterward.

### Rollover
- Runs on launch, whenever the scene becomes active, and on
  `UIApplication.significantTimeChangeNotification`, which fires at local
  midnight, when every period boundary falls.
- For each template that is active, not deleted, and whose `anchorDate <=
  today`: compute the current period `[start, end)` as date-only values. If
  no item exists with the deterministic id, create it, with the title copied
  from the template, not completed, and `periodEnd = end`.
- Only the current period is created. Missed past periods are not
  backfilled.
- Edits, pause and remove bump `updatedAt` and set `updatedByPeerId` on the
  changed record, so records are sync-ready.

## Tooling deliverables
- `source/frontend/project.yml` (XcodeGen): app target + unit test target, iOS 26,
  team/bundle above, Swift 6 language mode.
- `.swiftlint.yml` enabling: function body length (warn ~20, error ~40
  lines; "~10 lines is the point to look" stays guidance), cyclomatic
  complexity warn 10, nesting depth 3, function parameter count warn 4.
- `.swiftformat` config (defaults + Swift version).
- `scripts/verify.sh [format-check|lint|build|test]`: the iOS stage runs
  `xcodegen generate`, then swiftformat --lint / swiftlint / `xcodebuild
  build` / `xcodebuild test` against an iOS 26 simulator; it skips iOS with
  a printed reason when `xcodebuild` is absent, and prints an explicit
  "backend: no project yet, skipped" for the TypeScript stage.
- `.craft-code.yml` `commands.*` filled in to point at `scripts/verify.sh`.

## Left to the builder
File/type names inside the layout, exact SwiftUI composition, the UUIDv5
namespace constant, simulator device name, test case breakdown, wording of
labels beyond those given above.
