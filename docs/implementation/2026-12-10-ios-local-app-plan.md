# Family Sync iOS — Increment 1 (Local-Only App) Implementation Plan

> **For agentic workers:** executed through craft-code's `dev-workflow` (worktree-setup → strict-tdd + code-style per task → adversarial-review → verification → finish-work). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A local-only Family Sync iPhone app: a mixed list of one-off and recurring todos, a detail/edit screen, and a Manage Recurring Todos screen. It persists with SwiftData, has a unit-tested pure `Domain/`, and is checked by `scripts/verify.sh`.

**Architecture:** `Domain/` holds plain Swift structs and pure functions: calendar days, recurrence periods, deterministic instance IDs, rollover, template edits and list ordering. It imports only Foundation and CryptoKit. `Persistence/` maps those structs to SwiftData records behind `TodoStore`. `App/` wires the store, clock, time zone and peer ID into two `@Observable` models in `Features/`, which the SwiftUI views call.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Swift Testing, XcodeGen, SwiftLint, SwiftFormat, Xcode 27 (iOS 27 SDK), deployment target iOS 26.

**Spec:** `docs/superpowers/specs/2026-12-10-ios-local-app-design.md` (with `docs/implementation/ios-app-design.md` and `docs/implementation/development-guidelines.md`).

## Global Constraints

- Deployment target **iOS 26.0**; bundle ID **`com.klinker.familysync`**; Development Team **`8WPTB2Y46J`**, automatic signing; display name **"Family Sync"**; Swift 6 language mode; iPhone only.
- `Domain/` imports nothing but `Foundation` (and `CryptoKit` for SHA-1). No SwiftUI, SwiftData or UIKit.
- All Domain date math uses `Calendar.utc` (Gregorian, `TimeZone(identifier: "UTC")`, `Locale(identifier: "en_US_POSIX")`). Never `Calendar.current`.
- Recurrence dates (`anchorDate`, period start, `periodEnd`) are `CalendarDay`, stored as a `Date` at 00:00:00Z of that Y-M-D. Only the UI and app layer touch the local time zone.
- `periodIdentifier` = `yyyy-MM-dd` of the period start. Instance id = UUID v5 with namespace `6f1c1f0e-3d7a-4b8e-9f43-2a5d8c7e1b90`, name = UTF-8 of `templateId.uuidString.lowercased() + "|" + periodIdentifier`.
- Every edit sets `updatedAt = now` and `updatedByPeerId = <install peer id>`.
- No SwiftData schema versioning or migrations.
- Lint thresholds: function body warn 20 / error 40 lines; cyclomatic complexity warn 10; nesting depth 3; parameter count warn 4.
- Code goes on branch `feat/ios-local-app` and gets a PR (Lane 2). Never commit code to `main`.
- **No production code without a test that demanded it.** Logic is unit-tested (Swift Testing). Every screen and flow is covered by the XCUITest acceptance suite, written up front in Task 1b and kept red until Tasks 6–8 turn it green.
- Acceptance runs use a per-test store: the app reads `FAMILYSYNC_STORE_URL` from its environment and, when set, opens its on-disk SwiftData store at that file URL instead of the default.
- Accessibility identifiers (the contract between views and acceptance tests, used verbatim):
  - **List:** `emptyState`, `addTodoButton`, `manageRecurringButton`. Per row: `row.<title>` (the row's NavigationLink), `toggle.<title>` (`accessibilityValue` "Done" / "Not done"), `schedule.<title>`.
  - **Add:** `titleField`, `schedulePicker` (segments "One-off" / "Repeats"), `unitPicker`, `intervalStepper`, `startDatePicker`, `addButton`.
  - **Detail:** `detailTitleField`, `doneToggle`, `deleteButton`, `nextOccurrence`, `templateTitleField`, `pauseToggle`, `removeTemplateButton`, `changesApplyFootnote`.
  - **Manage:** `templateRow.<title>`, `templateStatus.<title>`.
- Simulator destination: `platform=iOS Simulator,name=iPhone 17,OS=26.4.1`, overridable with the `IOS_SIM_DESTINATION` environment variable.

## Review Focus

1. **Blank or whitespace-only titles** must not create a todo; Add is disabled. Pinned in Task 3 (`TodoTitleTests`).
2. **Month-end and leap-day anchors:**
   - A monthly todo anchored Jan 31 gives Feb 28, Mar 31, Apr 30.
   - A yearly todo anchored Feb 29 2028 gives Feb 28 2029.
   - Neither should ever skip or duplicate a period.
   Pinned in Task 2 (`RecurrencePeriodTests`).
3. **East-of-UTC phones:** at 00:30 local on Mar 1 in Sydney, "today" is Mar 1, not Feb 28. Pinned in Task 2 (`CalendarDayTests.localDayEastOfUTC`).
4. **A removed or paused template's current instance** stays visible and completable until its `periodEnd`, then disappears. Pinned in Task 4 (`VisibleTodosTests`).
5. **The app left open across midnight or a period boundary** rolls over without relaunching. It's driven by `significantTimeChangeNotification` in Task 6. The model-level test is `TodoListModelTests.refreshAfterClockAdvanceRollsOver`.

## Increments

| # | Increment | Depends on | Criteria (spec section) |
|---|---|---|---|
| 1 | Scaffold, tooling, `verify.sh`, acceptance harness | — | Tooling deliverables |
| 1b | Acceptance tests A1–A3 written and **seen failing** | 1 | Main list; Add; Detail screen; Manage; the two `.feature` files |
| 2 | `CalendarDay` + period math | 1 | Time handling; Review Focus 2, 3 |
| 3 | Records, edit stamps, instance IDs, title rule | 2 | Deterministic instance IDs; Review Focus 1 |
| 4 | Rollover, template edits, visible list — **[independent of 5]** | 3 | Rollover; Design correction; Main list; Review Focus 4 |
| 5 | Persistence (`TodoStore` + SwiftData) — **[independent of 4]** | 3 | How it's built: Persistence |
| 6 | App wiring, list model, main list, add sheet → **A1 green** | 1b, 4, 5 | Main list; Add; Review Focus 5 |
| 7 | Detail screen + template editing → **A2 green** | 6 | Detail screen |
| 8 | Manage Recurring Todos → **A3 green** | 7 | Manage Recurring Todos |
| 9 | On-device build, docs, PR | 8 | Goals; Identity/signing |

4 and 5 touch disjoint files: Task 5 must **not** edit `FamilySyncTests/Support/Fixtures.swift`. It defines its own local test values instead. Everything else is sequential.

**Double loop.** The outer loop is the XCUITest acceptance suite (Task 1b): written first, seen failing for the right reason, and kept red while the inner strict-tdd tasks land; Tasks 6–8 each finish by turning one acceptance test green. The inner loop is every task's Swift Testing unit tests, each seen failing before its code is written.

---

## File Structure

```
.gitignore                      # + source/frontend/*.xcodeproj, DerivedData, .build
.swiftlint.yml  .swiftformat
.craft-code.yml                 # commands.* -> scripts/verify.sh
scripts/verify.sh
source/frontend/project.yml                 # XcodeGen
source/frontend/FamilySync/
  FamilySyncApp.swift           # @main, builds AppContext, scenePhase/midnight hooks
  App/
    AppContext.swift            # store + peerId + clock + timeZone; today, stamp
    PeerIdentity.swift          # per-install UUID in UserDefaults
    RolloverRunner.swift        # runRollover(_:) — Domain rollover against the store
  Domain/
    CalendarDay.swift           # date-only value + Calendar.utc
    RecurrenceRule.swift        # unit + interval, Period, currentPeriod(...)
    EditStamp.swift             # EditStamp + SyncRecord.edited(by:_:)
    TodoItem.swift              # TodoItem, TodoKind, instanceID(...)
    RecurringTemplate.swift     # RecurringTemplate, changingRule, nextOccurrence, status
    UUIDv5.swift
    Rollover.swift              # dueInstance(for:today:stamp:)
    VisibleTodos.swift          # visibleTodos(_:today:)
    TodoTitle.swift             # normalizedTitle(_:)
    TodoStore.swift             # protocol
  Persistence/
    Records.swift               # @Model TodoItemRecord, RecurringTemplateRecord + mapping
    SwiftDataTodoStore.swift
  Features/
    Todos/  TodoListModel.swift  TodoListView.swift  TodoRowView.swift
            AddTodoView.swift  TodoDetailView.swift  ScheduleLabel.swift
    Recurring/  RecurringTemplatesModel.swift  ManageRecurringView.swift
                TemplateEditorSection.swift
source/frontend/FamilySyncTests/
  Domain/  CalendarDayTests  RecurrencePeriodTests  InstanceIDTests  TodoTitleTests
           RolloverTests  TemplateEditTests  VisibleTodosTests
  Persistence/  SwiftDataTodoStoreTests
  Features/  TodoListModelTests  RecurringTemplatesModelTests  ScheduleLabelTests
  Support/  Fixtures.swift      # day(_:_:_:), sampleTemplate(...), FixedClock
```

---

### Task 1: Branch, project scaffold, tooling, `verify.sh`

**Files:**
- Create: `source/frontend/project.yml`, `source/frontend/FamilySync/FamilySyncApp.swift` (placeholder `Text("Family Sync")`), `source/frontend/FamilySyncTests/SmokeTests.swift`, `.swiftlint.yml`, `.swiftformat`, `scripts/verify.sh`
- Modify: `.gitignore` (create if absent), `.craft-code.yml` (uncomment/fill `commands`)

**Interfaces:**
- Produces: `scripts/verify.sh [format-check|lint|build|test]`; XcodeGen project with scheme `FamilySync` (app + `FamilySyncTests`, `@testable import FamilySync`).

- [ ] **Step 1: Tools** (the worktree on `feat/ios-local-app` already exists, from worktree-setup)
  Run: `brew install swiftlint swiftformat`
  Expected: `swiftlint version` and `swiftformat --version` both print a version.

- [ ] **Step 2: Write `source/frontend/project.yml`**
  - `name: FamilySync`, `options.deploymentTarget.iOS: "26.0"`.
  - Target `FamilySync` (`application`, sources `FamilySync`), with settings:
    - `PRODUCT_BUNDLE_IDENTIFIER: com.klinker.familysync`
    - `DEVELOPMENT_TEAM: 8WPTB2Y46J`
    - `CODE_SIGN_STYLE: Automatic`
    - `SWIFT_VERSION: "6.0"`
    - `TARGETED_DEVICE_FAMILY: "1"`
    - `GENERATE_INFOPLIST_FILE: YES`
    - `INFOPLIST_KEY_CFBundleDisplayName: "Family Sync"`
    - `INFOPLIST_KEY_UILaunchScreen_Generation: YES`
    - `MARKETING_VERSION: "0.1.0"`
    - `CURRENT_PROJECT_VERSION: "1"`
  - Target `FamilySyncTests` (`bundle.unit-test`, sources `FamilySyncTests`, depends on `FamilySync`).
  - Target `FamilySyncAcceptanceTests` (`bundle.ui-testing`, sources `FamilySyncAcceptanceTests`, `TEST_TARGET_NAME: FamilySync`).
  - Scheme `FamilySync`: tests `FamilySyncTests` only, so the fast suite stays fast.
  - Scheme `FamilySyncAcceptance`: tests `FamilySyncAcceptanceTests` only.

- [ ] **Step 3: Smoke test + app placeholder**
  `SmokeTests.swift`: `@Test func appTargetLinks() { #expect(Bool(true)) }` with `@testable import FamilySync`.

- [ ] **Step 4: Lint/format configs**
  - `.swiftlint.yml`:
    - `included: [source/frontend]`
    - `function_body_length: {warning: 20, error: 40}`
    - `cyclomatic_complexity: {warning: 10}`
    - `nesting: {type_level: 3, function_level: 3}`
    - `function_parameter_count: {warning: 4}`
    - `force_unwrapping` opt-in enabled
  - `.swiftformat`: `--swiftversion 6.0`.

- [ ] **Step 5: Write `scripts/verify.sh`** (bash, `set -euo pipefail`, executable)
  - Stages are `format-check lint build test`. No argument runs all four in order; an unknown argument exits 2 with usage.
  - **iOS stage:** if `command -v xcodebuild` is missing, print `iOS: xcodebuild not found — skipped` and continue. Otherwise, per stage:
    - `format-check` → `swiftformat --lint source/frontend`
    - `lint` → `swiftlint lint --strict`
    - `build` → `(cd source/frontend && xcodegen generate) && xcodebuild -project source/frontend/FamilySync.xcodeproj -scheme FamilySync -destination "$DEST" build`
    - `test` → the same, with `test`
  - `DEST="${IOS_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone 17,OS=26.4.1}"`. Pipe xcodebuild through `xcbeautify` if installed, otherwise `-quiet`.
  - **`acceptance` stage** (not part of the no-argument run, which stays fast; run explicitly and in CI):
    - `xcodegen generate`
    - `rm -rf artifacts/acceptance`
    - `xcodebuild test -scheme FamilySyncAcceptance -destination "$DEST" -resultBundlePath artifacts/acceptance/FamilySyncAcceptance.xcresult`
    - On failure, print the result bundle path.
  - **Backend stage:** print `backend: no project yet — skipped`.
  - The exit code is non-zero if any stage that ran failed.

- [ ] **Step 6: `.gitignore` + `.craft-code.yml`**
  - `.gitignore`: add `source/frontend/*.xcodeproj/`, `DerivedData/`, `.build/`, `*.xcuserstate`.
  - `.gitignore`: also add `artifacts/`.
  - `.craft-code.yml`:
    - `commands`: set `build`, `test`, `lint`, `format_check` and `acceptance` to `scripts/verify.sh <stage>`
    - add `acceptance_env: { project_name: family-sync-local-sim, destination: "<DEST default>" }` with a comment that increment 1 has no backend and each test gets a fresh store via `FAMILYSYNC_STORE_URL`
    - add `diagnostics: { artifacts_dir: artifacts/acceptance }`
    - delete the "pre-implementation" header paragraph that says these must stay unset

- [ ] **Step 7: Acceptance harness**
  `FamilySyncAcceptanceTests/Support/AcceptanceTestCase.swift` is a base `XCTestCase` with:
  - `var app: XCUIApplication`, launched in `setUp` with `launchEnvironment["FAMILYSYNC_STORE_URL"]` set to a unique file in `NSTemporaryDirectory()`, named with a fresh UUID plus `.store`
  - `func relaunch()`, which terminates and launches again with the same store URL
  - `continueAfterFailure = false`
  - in `tearDown`, when the test failed: attach `XCUIScreen.main.screenshot()` and `app.debugDescription` (the element tree), both with `.lifetime = .keepAlways`

  Add `HarnessSmokeTest.testAppLaunches`, which asserts `app.wait(for: .runningForeground, timeout: 10)`.

- [ ] **Step 8: Verify**
  Run: `scripts/verify.sh && scripts/verify.sh acceptance`
  Expected:
  - all four iOS stages pass (`** TEST SUCCEEDED **`, 1 unit test), and the backend skip message is printed
  - the acceptance stage passes `testAppLaunches` and writes `artifacts/acceptance/FamilySyncAcceptance.xcresult`

- [ ] **Step 9: Commit**
  `git add -A && git commit -m "build: scaffold FamilySync iOS project, lint/format config, verify.sh, acceptance harness"`

---

### Task 1b: Acceptance tests — written first, seen failing

**Files:**
- Create: `source/frontend/FamilySyncAcceptanceTests/TodoListAcceptanceTests.swift` (A1), `TodoDetailAcceptanceTests.swift` (A2), `ManageRecurringAcceptanceTests.swift` (A3)
- Create: `source/frontend/FamilySyncAcceptanceTests/Support/Screens.swift`. These are thin helpers over the identifiers in Global Constraints:
  - `addOneOff(_ title: String)`
  - `addRecurring(_ title: String, unit: String = "Week", interval: Int = 1)`, which leaves the start date at today
  - `row(_ title: String) -> XCUIElement`, `toggle(_:)`, `schedule(_:)`
  - `openManage()`

**Interfaces:**
- Consumes: `AcceptanceTestCase` (Task 1).
- Produces: the outer tests that Tasks 6–8 must turn green, unchanged. A test may be edited only to fix a harness bug; the expected behavior stays as written.

- [ ] **Step 1: Write A1 — `testAddCompleteAndDeleteTodos`** (from `shared-todo-list.feature`)
  1. On launch, `emptyState` exists.
  2. `addOneOff("Pick up dry cleaning")` → `schedule("Pick up dry cleaning")` has label "One-off".
  3. `addRecurring("Take out the trash")` → `schedule("Take out the trash")` has label "Weekly". Both rows are in the same list, and `emptyState` no longer exists.
  4. Tap `toggle("Take out the trash")` → its value is "Done".
  5. Swipe left on `row("Pick up dry cleaning")` and tap "Delete" → the row no longer exists.
  6. `relaunch()` → "Take out the trash" still exists and its toggle value is "Done"; "Pick up dry cleaning" is still gone.

- [ ] **Step 2: Write A2 — `testEditingFromDetail`** (from `recurring-todo-set-management.feature` "Renaming…only affects future periods")
  1. `addOneOff("Call plumber")`, open `row`, replace the text in `detailTitleField` with "Call the plumber", go back → `row("Call the plumber")` exists.
  2. `addRecurring("Water the plants")` and open its row:
     - `changesApplyFootnote` exists, and `nextOccurrence` has a non-empty label;
     - replace the text in `templateTitleField` with "Water the garden" and submit;
     - go back → `row("Water the plants")` still exists and `row("Water the garden")` does not.
  3. Open `row("Water the plants")` again, tap `doneToggle`, go back → `toggle("Water the plants")` value is "Done".

- [ ] **Step 3: Write A3 — `testManagingTheRecurringSet`** (from `recurring-todo-set-management.feature`)
  1. `addRecurring("Take out the trash")`, then `addRecurring("Water the plants", unit: "Week", interval: 2)`.
  2. `openManage()` → `templateRow("Take out the trash")` is above `templateRow("Water the plants")` (compare `frame.minY`), and `schedule` labels read "Weekly" and "Every 2 weeks".
  3. Tap Edit, drag the reorder handle of "Water the plants" above "Take out the trash", tap Done → it's now above.
  4. `relaunch()`, then `openManage()` → the order persisted.
  5. Open "Water the plants" and switch `pauseToggle` off-to-paused, go back → `templateStatus("Water the plants")` has label "Paused".
  6. Open "Take out the trash", tap `removeTemplateButton`, confirm → `templateRow("Take out the trash")` no longer exists.
  7. Go back to the list → `row("Take out the trash")` still exists. This period's instance is untouched.

- [ ] **Step 4: Run and confirm each fails for the right reason**
  Run: `scripts/verify.sh acceptance`
  Expected: A1, A2 and A3 fail on a missing element (`emptyState`, `addTodoButton`, …), **not** on launch, crash or harness errors, and `testAppLaunches` still passes. If a failure is anything else, fix the harness before moving on.

- [ ] **Step 5: Commit** (red acceptance tests are expected on this branch until Task 8)
  `git commit -m "test(acceptance): todo list, detail editing, and recurring set journeys (red)"`

---

### Task 2: `CalendarDay`, `RecurrenceRule`, period math

**Files:**
- Create: `source/frontend/FamilySync/Domain/CalendarDay.swift`, `source/frontend/FamilySync/Domain/RecurrenceRule.swift`, `source/frontend/FamilySyncTests/Support/Fixtures.swift`
- Test: `source/frontend/FamilySyncTests/Domain/CalendarDayTests.swift`, `source/frontend/FamilySyncTests/Domain/RecurrencePeriodTests.swift`

**Interfaces:**
- Produces:
  - `extension Calendar { static let utc: Calendar }`
  - `struct CalendarDay: Hashable, Comparable, Sendable`, with:
    - `let date: Date` (00:00:00Z)
    - `init(year: Int, month: Int, day: Int)`
    - `init(containing instant: Date, in timeZone: TimeZone)`
    - `init(storedDate: Date)`, which normalizes to the UTC Y-M-D of that date
    - `var identifier: String`, built from UTC components with `String(format: "%04d-%02d-%02d", ...)` and not with a `DateFormatter`
  - `enum RecurrenceUnit: String, CaseIterable, Sendable { case day, week, month, year }`
  - `struct RecurrenceRule: Hashable, Sendable`, with:
    - `let unit: RecurrenceUnit; let interval: Int`
    - `init(unit:interval:)`, with `precondition(interval >= 1)`
    - `static let weekly`
  - `struct Period: Hashable, Sendable { let start: CalendarDay; let end: CalendarDay }`
  - `extension CalendarDay { func adding(_ rule: RecurrenceRule, times n: Int) -> CalendarDay }`. Always computed from `self`: weeks are `7 * interval * n` days; months and years use `Calendar.utc.date(byAdding:)`.
  - `func currentPeriod(anchor: CalendarDay, rule: RecurrenceRule, today: CalendarDay) -> Period?`, returning `nil` when `today < anchor`.
  - Test support: `func day(_ y: Int, _ m: Int, _ d: Int) -> CalendarDay`.

- [ ] **Step 1: Write failing tests**

```swift
@Test func identifierIsZeroPadded() { #expect(day(2026, 3, 7).identifier == "2026-03-07") }
@Test func storedDateHasNoTimeOfDay() {
    #expect(day(2026, 12, 17).date == ISO8601DateFormatter().date(from: "2026-12-17T00:00:00Z"))
}
@Test func localDayEastOfUTC() {   // 2026-02-28T13:30Z == Mar 1 00:30 in Sydney (AEDT)
    let instant = ISO8601DateFormatter().date(from: "2026-02-28T13:30:00Z")!
    #expect(CalendarDay(containing: instant, in: TimeZone(identifier: "Australia/Sydney")!) == day(2026, 3, 1))
}
@Test func localDayWestOfUTC() {   // 2026-03-01T03:00Z == Feb 28 21:00 in Chicago
    let instant = ISO8601DateFormatter().date(from: "2026-03-01T03:00:00Z")!
    #expect(CalendarDay(containing: instant, in: TimeZone(identifier: "America/Chicago")!) == day(2026, 2, 28))
}
```

```swift
// RecurrencePeriodTests
@Test func beforeAnchorHasNoPeriod() {
    #expect(currentPeriod(anchor: day(2026, 12, 20), rule: .weekly, today: day(2026, 12, 19)) == nil)
}
@Test func weeklyOnAnchorDay() {
    #expect(currentPeriod(anchor: day(2026, 12, 2), rule: .weekly, today: day(2026, 12, 2))
            == Period(start: day(2026, 12, 2), end: day(2026, 12, 9)))
}
@Test func weeklyLastDayOfPeriod() {
    #expect(currentPeriod(anchor: day(2026, 12, 2), rule: .weekly, today: day(2026, 12, 8))?.start == day(2026, 12, 2))
}
@Test func biWeekly() {
    let rule = RecurrenceRule(unit: .week, interval: 2)
    #expect(currentPeriod(anchor: day(2026, 12, 2), rule: rule, today: day(2026, 12, 20))
            == Period(start: day(2026, 12, 16), end: day(2026, 12, 30)))
}
@Test func everyThreeDays() {
    #expect(currentPeriod(anchor: day(2026, 12, 1), rule: .init(unit: .day, interval: 3), today: day(2026, 12, 7))?.start == day(2026, 12, 7))
}
@Test func monthlySameDayOfMonth() {
    #expect(currentPeriod(anchor: day(2026, 3, 1), rule: .init(unit: .month, interval: 1), today: day(2026, 3, 31))
            == Period(start: day(2026, 3, 1), end: day(2026, 4, 1)))
}
@Test(arguments: [
    (day(2027, 2, 27), day(2027, 1, 31), day(2027, 2, 28)),
    (day(2027, 2, 28), day(2027, 2, 28), day(2027, 3, 31)),
    (day(2027, 4, 15), day(2027, 3, 31), day(2027, 4, 30)),
])
func monthlyClampsFromJan31(today: CalendarDay, start: CalendarDay, end: CalendarDay) {
    #expect(currentPeriod(anchor: day(2027, 1, 31), rule: .init(unit: .month, interval: 1), today: today)
            == Period(start: start, end: end))
}
@Test func yearlyFromLeapDay() {
    #expect(currentPeriod(anchor: day(2028, 2, 29), rule: .init(unit: .year, interval: 1), today: day(2029, 3, 1))
            == Period(start: day(2029, 2, 28), end: day(2030, 2, 28)))
}
```

- [ ] **Step 2: Run and confirm failure**
  Run: `scripts/verify.sh test`
  Expected: build failure because `CalendarDay` and `currentPeriod` are undefined.

- [ ] **Step 3: Implement**
  `Calendar.date(byAdding:)` and `date(from:)` never return nil for UTC Gregorian values, so unwrap with a `guard … else { preconditionFailure("UTC Gregorian arithmetic failed") }` rather than `!`. `currentPeriod` estimates `n` from a whole-unit difference, then corrects it, so clamped months can't be off by one:

```swift
guard today >= anchor else { return nil }
var n = estimatedIndex(anchor: anchor, rule: rule, today: today) // floor of days/(7·interval) etc. via Calendar.utc.dateComponents
while anchor.adding(rule, times: n + 1) <= today { n += 1 }
while anchor.adding(rule, times: n) > today { n -= 1 }
return Period(start: anchor.adding(rule, times: n), end: anchor.adding(rule, times: n + 1))
```

- [ ] **Step 4: Run tests and confirm they pass**
  Run: `scripts/verify.sh test`
  Expected: PASS.

- [ ] **Step 5: Commit**
  `git commit -am "feat(domain): calendar days and recurrence period math"` (`git add` the new files first).

---

### Task 3: Records, edit stamps, instance IDs, title rule

**Files:**
- Create: `Domain/EditStamp.swift`, `Domain/TodoItem.swift`, `Domain/RecurringTemplate.swift`, `Domain/UUIDv5.swift`, `Domain/TodoTitle.swift`
- Test: `FamilySyncTests/Domain/InstanceIDTests.swift`, `FamilySyncTests/Domain/TodoTitleTests.swift`

**Interfaces:**
- Consumes: `CalendarDay` and `RecurrenceRule` (Task 2).
- Produces:
  - `struct EditStamp: Sendable { let now: Date; let peerId: String }`
  - `protocol SyncRecord { var updatedAt: Date { get set }; var updatedByPeerId: String { get set } }`, plus `extension SyncRecord { func edited(by stamp: EditStamp, _ change: (inout Self) -> Void) -> Self }`, which applies the change and then stamps it.
  - `enum TodoKind: String, Sendable { case recurring, adhoc }`
  - `struct TodoItem: Identifiable, Hashable, Sendable, SyncRecord`, with fields exactly as in `ios-app-design.md`:
    - `id: UUID`, `title: String`, `kind: TodoKind`
    - `recurringTemplateId: UUID?`, `periodIdentifier: String?`, `periodEnd: CalendarDay?`
    - `isCompleted: Bool`, `isDeleted: Bool`
    - `createdAt: Date`, `updatedAt: Date`, `updatedByPeerId: String`
    - `assignedToSub` is **omitted** (assignment is a later increment).
  - `static func TodoItem.newOneOff(title: String, stamp: EditStamp) -> TodoItem`, which uses a random id, `createdAt = stamp.now`, and is not completed.
  - `static func TodoItem.instanceID(templateId: UUID, periodIdentifier: String) -> UUID`
  - `struct RecurringTemplate: Identifiable, Hashable, Sendable, SyncRecord`, with fields `id`, `title`, `order: Int`, `recurrenceRule`, `anchorDate: CalendarDay`, `isActive`, `isDeleted`, `updatedAt`, `updatedByPeerId`.
  - `func uuidV5(namespace: UUID, name: String) -> UUID`, implemented with SHA-1 via `Insecure.SHA1`. Take the first 16 bytes, then set `b[6] = b[6] & 0x0F | 0x50` and `b[8] = b[8] & 0x3F | 0x80`.
  - `func normalizedTitle(_ raw: String) -> String?`, which trims whitespace and newlines and returns nil if the result is empty.

- [ ] **Step 1: Write failing tests**

```swift
@Test func uuidV5MatchesRFCVector() {
    let dns = UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8")!
    #expect(uuidV5(namespace: dns, name: "python.org") == UUID(uuidString: "886313e1-3b8a-5372-9b90-0c9aee199e5d"))
}
@Test func instanceIDIsPinned() {
    let template = UUID(uuidString: "3F2504E0-4F89-41D3-9A0C-0305E82C3301")!   // uppercase on purpose: must be lowercased
    #expect(TodoItem.instanceID(templateId: template, periodIdentifier: "2026-12-17")
            == UUID(uuidString: "893e4dac-8159-5f73-a34e-890b12974243"))
}
@Test func differentPeriodsDifferentIDs() { /* same template, "2026-12-17" vs "2026-12-24" → != */ }
@Test(arguments: ["", "   ", "\n\t "]) func blankTitlesRejected(raw: String) { #expect(normalizedTitle(raw) == nil) }
@Test func titleTrimmed() { #expect(normalizedTitle("  Take out the trash \n") == "Take out the trash") }
```

- [ ] **Step 2: Run and confirm failure**
  Run: `scripts/verify.sh test`
  Expected: compile failure because the symbols are undefined.

- [ ] **Step 3: Implement** the signatures above.

- [ ] **Step 4: Run tests and confirm they pass**
  Run: `scripts/verify.sh test`
  Expected: PASS.

- [ ] **Step 5: Commit**
  `git commit -m "feat(domain): todo/template records, edit stamps, deterministic instance ids"`

---

### Task 4: Rollover, template edits, visible list

**Files:**
- Create: `Domain/Rollover.swift`, `Domain/VisibleTodos.swift`
- Modify: `Domain/RecurringTemplate.swift`
- Test: `FamilySyncTests/Domain/RolloverTests.swift`, `FamilySyncTests/Domain/TemplateEditTests.swift`, `FamilySyncTests/Domain/VisibleTodosTests.swift`
- Modify: `FamilySyncTests/Support/Fixtures.swift`. Add:
  - `sampleTemplate(anchor:rule:isActive:isDeleted:)`
  - `let stamp = EditStamp(now: Date(timeIntervalSince1970: 1_800_000_000), peerId: "peer-A")`

**Interfaces:**
- Consumes: Tasks 2–3.
- Produces:
  - `func dueInstance(for template: RecurringTemplate, today: CalendarDay, stamp: EditStamp) -> TodoItem?`. It returns nil if the template is inactive or deleted, or if `today < anchorDate`. Otherwise it returns the current period's instance:
    - `id = instanceID(...)`, `title = template.title`, `kind = .recurring`
    - `periodIdentifier = period.start.identifier`, `periodEnd = period.end`
    - `createdAt = updatedAt = stamp.now`, not completed
  - `extension RecurringTemplate`:
    - `func changingRule(to rule: RecurrenceRule, today: CalendarDay, stamp: EditStamp) -> RecurringTemplate`
    - `func nextOccurrence(today: CalendarDay) -> CalendarDay?`. It returns nil if paused or deleted. If `today < anchorDate` it returns `anchorDate`; otherwise it returns the current period's `end`.
  - `func visibleTodos(_ items: [TodoItem], today: CalendarDay) -> [TodoItem]`. It drops deleted items and recurring items with `periodEnd <= today`. Incomplete items come before completed ones; within each group the oldest `createdAt` comes first, with `id.uuidString` as the tiebreaker.

- [ ] **Step 1: Write failing tests**
  - **`RolloverTests`:**
    - `activeTemplateYieldsCurrentPeriodInstance`: anchor Dec 2, weekly, today Dec 10 → `periodIdentifier == "2026-12-09"`, `periodEnd == day(2026,12,16)`, title copied, `!isCompleted`.
    - `sameInputsSameID`: two calls with different stamps → equal `id`.
    - `pausedYieldsNothing`, `deletedYieldsNothing`, `futureAnchorYieldsNothing`: each → nil.
  - **`TemplateEditTests`:**
    - `ruleChangeReanchorsAtEndOfCurrentPeriod`: weekly, anchor Dec 2, today Dec 10, change to monthly → `anchorDate == day(2026,12,16)`, `recurrenceRule` monthly, `updatedAt == stamp.now`, `updatedByPeerId == "peer-A"`.
    - `ruleChangeLeavesCurrentInstanceIDAlone`: `dueInstance` for the edited template at Dec 10 → nil (anchor is in the future), so the existing Dec 9 instance is the only one.
    - `firstNewPeriodStartsAtNewAnchor`: after the change, `dueInstance(today: Dec 16).periodIdentifier == "2026-12-16"` and `periodEnd == day(2027,1,16)`.
    - `ruleChangeWithFutureAnchorKeepsAnchor`: anchor Dec 20, today Dec 10 → `anchorDate` stays Dec 20 and only the rule changes.
    - `secondRuleChangeSamePeriodKeepsAnchor`: weekly→monthly at Dec 10 (anchor becomes Dec 16), then monthly→yearly at Dec 11 → anchor still Dec 16, rule yearly.
    - `nextOccurrence`: active → current `end`; future anchor → anchor; paused → nil.
  - **`VisibleTodosTests`:**
    - `hidesDeleted`
    - `hidesRecurringAfterPeriodEnd`: `periodEnd == today` → hidden; `periodEnd == today + 1` → shown.
    - `oneOffNeverExpires`
    - `removedTemplatesInstanceStillVisibleUntilPeriodEnd`: the item stays visible; visibility depends only on the item.
    - `incompleteBeforeCompletedOldestFirst`: three items with the expected order asserted.

- [ ] **Step 2: Run and confirm failure**
  Run: `scripts/verify.sh test`
  Expected: compile failure.

- [ ] **Step 3: Implement.**
  `changingRule`:
  - if `anchorDate > today`: change only the rule;
  - otherwise: set `anchorDate = currentPeriod(anchor:rule: old, today:)!.end`. The period is non-nil because `anchorDate <= today`; use `guard let` and a `preconditionFailure` message rather than `!`.
  - Either way it goes through `edited(by:)`.

- [ ] **Step 4: Run tests and confirm they pass**
  Run: `scripts/verify.sh test`
  Expected: PASS.

- [ ] **Step 5: Commit**
  `git commit -m "feat(domain): rollover, template rule changes, visible list ordering"`

---

### Task 5: Persistence — `TodoStore` + SwiftData

**Files:**
- Create: `Domain/TodoStore.swift`, `Persistence/Records.swift`, `Persistence/SwiftDataTodoStore.swift`
- Test: `FamilySyncTests/Persistence/SwiftDataTodoStoreTests.swift`

**Interfaces:**
- Consumes: `TodoItem`, `RecurringTemplate`, `CalendarDay(storedDate:)`.
- Produces:
  - `@MainActor protocol TodoStore: AnyObject`, with:
    - `func items() throws -> [TodoItem]`
    - `func templates() throws -> [RecurringTemplate]`
    - `func item(id: UUID) throws -> TodoItem?`
    - `func upsert(_ item: TodoItem) throws`
    - `func upsert(_ template: RecurringTemplate) throws`
  - `@MainActor final class SwiftDataTodoStore: TodoStore`, with `init(container: ModelContainer)`, `static func onDisk(url: URL? = nil) throws -> SwiftDataTodoStore` (`nil` → the default application-support location) and `static func inMemory() throws -> SwiftDataTodoStore`.
  - `@Model final class TodoItemRecord` and `@Model final class RecurringTemplateRecord`:
    - `@Attribute(.unique) var id: UUID`
    - the rule is stored as `unitRaw: String` plus `interval: Int`, and `CalendarDay` as a `Date`
    - each has `init(_:)`, `func update(from:)` and `var domain`
  - Upsert fetches by id; it updates the record if one exists and inserts otherwise, then saves.

- [ ] **Step 1: Write failing tests** (all against `inMemory()`):
  - `upsertThenReadItemRoundTrips`: a recurring item with `periodEnd` → `items() == [item]`.
  - `upsertSameIDReplaces`: completing and re-upserting gives one item, `isCompleted == true`.
  - `templateRoundTripsRuleAndAnchor`: `{.month, 3}` and anchor `day(2027,1,31)` come back equal.
  - `itemByIDMissingIsNil`
  - `onDiskURLPersistsAcrossInstances`: `onDisk(url: <temp file>)`; upsert; a second `onDisk(url:)` at the same URL reads the item back.

- [ ] **Step 2: Run and confirm failure**
  Run: `scripts/verify.sh test`
  Expected: FAIL.

- [ ] **Step 3: Implement.**

- [ ] **Step 4: Run tests and confirm they pass**
  Run: `scripts/verify.sh test`
  Expected: PASS.

- [ ] **Step 5: Commit**
  `git commit -m "feat(persistence): SwiftData TodoStore"`

---

### Task 6: App wiring, list model, main list, add sheet

**Files:**
- Create:
  - `App/AppContext.swift`, `App/PeerIdentity.swift`, `App/RolloverRunner.swift`
  - `Features/Todos/TodoListModel.swift`, `Features/Todos/ScheduleLabel.swift`
  - `Features/Todos/TodoListView.swift`, `Features/Todos/TodoRowView.swift`, `Features/Todos/AddTodoView.swift`
  - `Features/Recurring/RecurringTemplatesModel.swift` (only `addRecurring` and `templates` in this task; Task 7 adds the edits)
- Modify: `FamilySyncApp.swift`
- Test: `FamilySyncTests/Features/TodoListModelTests.swift`, `FamilySyncTests/Features/ScheduleLabelTests.swift`. Add a `FixedClock` to Fixtures: a class with `var now: Date` and `func advance(days: Int)`.

**Interfaces:**
- Consumes: everything from Tasks 2–5.
- Produces:
  - `@MainActor struct AppContext`, with:
    - `let store: any TodoStore; let peerId: String; let now: () -> Date; let timeZone: () -> TimeZone`
    - `var today: CalendarDay`, which is `CalendarDay(containing: now(), in: timeZone())`
    - `var stamp: EditStamp`
  - `enum PeerIdentity { static func load(from defaults: UserDefaults = .standard) -> String }`, which creates and stores a lowercase random UUID string under the key `"peerId"` on first use.
  - `@MainActor func runRollover(_ ctx: AppContext) throws`. For each template, it upserts `dueInstance` only if `store.item(id:)` is nil.
  - `@MainActor @Observable final class TodoListModel`, with:
    - `init(context: AppContext)`
    - `private(set) var visible: [TodoItem]`, `private(set) var templatesByID: [UUID: RecurringTemplate]`, `var errorMessage: String?`
    - `func refresh()` (rollover, then reload)
    - `func addOneOff(title: String) -> Bool` (false if the title is blank)
    - `func toggleCompleted(_ id: UUID)`, `func delete(_ id: UUID)`, `func rename(_ id: UUID, to title: String) -> Bool`
    - errors from the store set `errorMessage`
  - `@MainActor @Observable final class RecurringTemplatesModel`, with:
    - `init(context:)`
    - `private(set) var templates: [RecurringTemplate]` (non-deleted, sorted by `order`)
    - `func reload()`
    - `func addRecurring(title: String, rule: RecurrenceRule, start: CalendarDay) -> Bool`, which sets `order = (max order ?? -1) + 1`, `isActive = true`, `anchorDate = start`, then calls `runRollover`.
  - `func scheduleLabel(for rule: RecurrenceRule?) -> String`:

    | rule | label |
    |---|---|
    | `nil` | "One-off" |
    | interval 1, day / week / month / year | "Daily" / "Weekly" / "Monthly" / "Yearly" |
    | interval N > 1 | "Every N days" / "weeks" / "months" / "years" |

- [ ] **Step 1: Write failing tests**
  - **`ScheduleLabelTests`:** a parameterized test over `nil`, `.weekly`, `{.week,2}` → "Every 2 weeks", `{.month,1}` → "Monthly", and `{.year,3}` → "Every 3 years".
  - **`TodoListModelTests`** use `SwiftDataTodoStore.inMemory()`, a `FixedClock` at `2026-12-10T15:00:00Z`, and `timeZone` = `America/Chicago`:
    - `addOneOffAppearsImmediately`
    - `blankOneOffRejected`: returns false, `visible` empty.
    - `addRecurringShowsInstanceAfterRefresh`: weekly, start = today → one visible item with `kind == .recurring`.
    - `futureStartNotVisible`: start = today + 3 → not visible.
    - `refreshAfterClockAdvanceRollsOver`: weekly; complete it; advance 7 days; `refresh()` → the visible instance is a new id and not completed.
    - `deleteOneOffHidesIt`
    - `toggleStampsPeer`: the stored item has `updatedByPeerId == ctx.peerId`.

- [ ] **Step 2: Run and confirm failure**
  Run: `scripts/verify.sh test`
  Expected: FAIL.

- [ ] **Step 3: Implement models + `runRollover` + `PeerIdentity`.**

- [ ] **Step 4: Run tests and confirm they pass**
  Run: `scripts/verify.sh test`
  Expected: PASS.

- [ ] **Step 5: Build the views.**
  - **`FamilySyncApp`:**
    - builds one `AppContext` (`SwiftDataTodoStore.onDisk()`, `PeerIdentity.load()`, `{ Date() }`, `{ TimeZone.current }`) and both models, injected via `.environment`
    - calls `listModel.refresh()` on `scenePhase == .active` and on `NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)`
    - if `onDisk()` throws, shows a plain error view; there's no migration path by design
    - opens the store with `SwiftDataTodoStore.onDisk(url: ProcessInfo.processInfo.environment["FAMILYSYNC_STORE_URL"].map(URL.init(fileURLWithPath:)))`
  - **`TodoListView`:**
    - a `NavigationStack` + `List(model.visible)`, where each row is a `NavigationLink(value: item.id)` to `TodoDetailView` (Task 7; a stub `Text` until then)
    - `.swipeActions` Delete only when `kind == .adhoc`
    - toolbar "+" opens the `AddTodoView` sheet; toolbar "Manage" (SF Symbol `repeat`) opens Manage (Task 8; a stub until then)
    - `ContentUnavailableView("No todos yet", systemImage: "checklist")` when empty
    - `.alert` bound to `errorMessage`
  - **`TodoRowView`:** a checkbox `Button` (`checkmark.circle.fill` / `circle`) toggles; the title is struck through and secondary when completed; the caption is `scheduleLabel(for: templatesByID[templateId]?.recurrenceRule)`. A recurring instance whose template is missing shows "Recurring".
  - **`AddTodoView`** (`Form`):
    - a title field
    - a `Picker` "One-off / Repeats" with One-off as the default
    - when Repeats: a unit picker (default `.week`), `Stepper("Every \(n) …", value:, in: 1...99)`, and `DatePicker("Starts", displayedComponents: .date)` with today as the default; convert it with `CalendarDay(containing: picked, in: .current)`
    - an "Add" button disabled while `normalizedTitle(title) == nil`
  - **Display of a `CalendarDay`:** format `day.date` with a `Date.FormatStyle` whose `timeZone` is UTC (a helper `CalendarDay.displayText` in `ScheduleLabel.swift`), so the shown Y-M-D never shifts.

- [ ] **Step 6: Verify**
  Run: `scripts/verify.sh && scripts/verify.sh acceptance`
  Expected: the unit stages pass. In acceptance, **A1 passes**; A2 and A3 still fail on missing detail and manage elements.

- [ ] **Step 7: Commit**
  `git commit -m "feat(app): todo list, add sheet, rollover on activate/midnight"`

---

### Task 7: Detail screen + template editing

**Files:**
- Create: `Features/Todos/TodoDetailView.swift`, `Features/Recurring/TemplateEditorSection.swift`
- Modify: `Features/Recurring/RecurringTemplatesModel.swift`, `Features/Todos/TodoListView.swift` (replace the stub)
- Test: `FamilySyncTests/Features/RecurringTemplatesModelTests.swift`

**Interfaces:**
- Consumes: `TodoListModel`, `RecurringTemplatesModel`, and `changingRule` / `nextOccurrence` (Task 4).
- Produces, on `RecurringTemplatesModel`:
  - `func template(id: UUID) -> RecurringTemplate?`
  - `func rename(_ id: UUID, to title: String) -> Bool`
  - `func changeRule(_ id: UUID, to rule: RecurrenceRule)`
  - `func setPaused(_ id: UUID, _ paused: Bool)`
  - `func remove(_ id: UUID)`
  - `var today: CalendarDay` (passes through `context.today`)

  Every method stamps via `edited(by:)`, upserts, then reloads.
- `TemplateEditorSection(templateID: UUID)` is a SwiftUI `Section` group that Task 8 reuses. It contains:
  - a title `TextField` that commits on submit
  - unit and interval controls that call `changeRule` on change
  - a "Next occurrence" row: `nextOccurrence(today:)?.displayText`, or "Paused"
  - a Pause/Resume toggle
  - a destructive "Remove from recurring set" button with a `.confirmationDialog`
  - a footer reading "Changes apply starting next period."

- [ ] **Step 1: Write failing tests**
  - `renameDoesNotTouchCurrentInstance`: add weekly "Water the plants", refresh the list, rename the template to "Water the garden" → the visible instance is still "Water the plants". Advance 7 days and refresh → "Water the garden". This is the feature's rename scenario.
  - `changeRuleKeepsCurrentInstance`: monthly → yearly at mid-period. The visible instance is unchanged, and `template.recurrenceRule` is yearly.
  - `pauseStopsFutureInstances`: pause; the current instance is still visible; advance a week and refresh → none visible.
  - `resumeRestoresRollover`
  - `removeHidesTemplateButKeepsInstance`: `templates` doesn't contain it; the list still shows this period's instance, and it can be toggled.

- [ ] **Step 2: Run and confirm failure**
  Run: `scripts/verify.sh test`
  Expected: FAIL.

- [ ] **Step 3: Implement the model methods.**

- [ ] **Step 4: Run tests and confirm they pass**
  Run: `scripts/verify.sh test`
  Expected: PASS.

- [ ] **Step 5: Build `TodoDetailView(itemID:)`** (`Form`, all dates displayed via `displayText` / local `createdAt.formatted()`):
  - **One-off:**
    - an editable title, via `TodoListModel.rename`
    - a "Done" toggle
    - "Created" (local time)
    - a destructive "Delete" button that pops back after deleting
  - **Recurring:**
    - the title (read-only, this period's copy)
    - a "Done" toggle
    - the schedule label
    - "This period": `periodStart.displayText – (periodEnd − 1 day).displayText`. Derive `periodStart` from `periodIdentifier`'s matching `CalendarDay`; add `init?(identifier:)` to `CalendarDay` with a unit test in `CalendarDayTests` (`"2026-03-07"` round-trips; `"bad"` → nil).
    - "Next occurrence": the template's `nextOccurrence`, or "Paused", or "Removed"
    - then `TemplateEditorSection` if the template exists and isn't deleted
  - Call `listModel.refresh()` on disappear so list labels and visibility update.

- [ ] **Step 6: Verify**
  Run: `scripts/verify.sh && scripts/verify.sh acceptance`
  Expected: the unit stages pass, and **A1 and A2 pass**. A3 still fails on Manage elements.

- [ ] **Step 7: Commit**
  `git commit -m "feat(app): todo detail screen with template editing"`

---

### Task 8: Manage Recurring Todos screen

**Files:**
- Create: `Features/Recurring/ManageRecurringView.swift`
- Modify: `Features/Recurring/RecurringTemplatesModel.swift`, `Features/Todos/TodoListView.swift`, `Features/Todos/AddTodoView.swift` (add `init(startsRepeating: Bool = false)`)
- Test: add to `RecurringTemplatesModelTests`

**Interfaces:**
- Produces:
  - `RecurringTemplatesModel.move(fromOffsets: IndexSet, toOffset: Int)`. It renumbers `order` as `0..<count` over the reordered non-deleted templates, and stamps and upserts only the templates whose `order` changed.
  - `func status(of template: RecurringTemplate) -> TemplateStatus`, where `enum TemplateStatus: Equatable { case active(next: CalendarDay), paused, startsOn(CalendarDay) }`. It lives in Domain (`RecurringTemplate.swift`) as `RecurringTemplate.status(today:)`.

- [ ] **Step 1: Write failing tests**
  - `moveReordersAndPersists`: templates A, B, C; move C to index 0 → `templates.map(\.title) == ["C","A","B"]`; a new model reading the same store sees the same order.
  - `moveStampsOnlyChanged`: B's `updatedAt` stays unchanged after swapping A and C.
  - In `TemplateEditTests`: `statusPaused`, `statusStartsOnFutureAnchor`, and `statusActiveNext`.

- [ ] **Step 2: Run and confirm failure**
  Run: `scripts/verify.sh test`
  Expected: FAIL.

- [ ] **Step 3: Implement.**

- [ ] **Step 4: Run tests and confirm they pass**
  Run: `scripts/verify.sh test`
  Expected: PASS.

- [ ] **Step 5: Build `ManageRecurringView`**
  - `List` of `templates`, with `.onMove` → `move`, and `EditButton` in the toolbar.
  - Each row shows the title, `scheduleLabel`, and a status caption: "Next: <date>", "Paused" or "Starts <date>".
  - Tapping a row pushes a `Form { TemplateEditorSection(templateID:) }`.
  - Toolbar "+" opens `AddTodoView(startsRepeating: true)`.
  - Present it from `TodoListView`'s Manage button as a `NavigationLink`/destination, and refresh the list model on return.

- [ ] **Step 6: Verify**
  Run: `scripts/verify.sh && scripts/verify.sh acceptance`
  Expected: everything passes, with **A1, A2 and A3 all green**.

- [ ] **Step 7: Commit**
  `git commit -m "feat(app): manage recurring todos screen with reorder"`

---

### Task 9: On-device check, docs, PR

**Files:**
- Modify: `docs/implementation/ios-app-design.md`: update the "Suggested project layout" block to the actual tree in this plan's File Structure, including the `App/` and `Recurring/` folders.
- Modify: `docs/implementation/implementation-guidance.md`: under "Verification", note that the iOS half of `scripts/verify.sh` exists, add the `acceptance` stage to the stage list, and note that the default simulator can be overridden with `IOS_SIM_DESTINATION`. In `acceptance-testing-design.md`, note that layer 2 started in increment 1 without sign-in, using a per-test `FAMILYSYNC_STORE_URL`.

- [ ] **Step 1: Full verification**
  Run: `scripts/verify.sh && scripts/verify.sh acceptance`
  Expected:
  - format-check, lint (strict, zero violations), build and unit tests all pass
  - the backend skip line is printed
  - all acceptance tests pass

- [ ] **Step 2: Physical device build**
  Run: `xcodebuild -project source/frontend/FamilySync.xcodeproj -scheme FamilySync -destination 'generic/platform=iOS' -allowProvisioningUpdates build`
  Expected: `** BUILD SUCCEEDED **`, signed with team `8WPTB2Y46J`. If provisioning needs an interactive Xcode sign-in, stop and ask Bryce to open the project in Xcode once and select his phone.

- [ ] **Step 3: Commit docs, push, open PR**
  - Commit the two doc updates.
  - Run `git push -u origin feat/ios-local-app`.
  - Run `gh pr create`. The body summarizes the increment, links the spec and this plan, and lists what was verified: test count from Step 1, the device build from Step 2, and the acceptance run (A1–A3 green).
  - Do **not** merge; Bryce merges.
