# Implementation Guidance

> **Related feature(s):** none directly — this is a handoff/process doc spanning all features.

This repo currently contains design/architecture docs only — no app code,
no CI, no backend, no infrastructure. All of that is deliberately deferred
to implementation on other machines/environments as needed. This doc is
the handoff checklist.

## Prerequisites
- **iOS**: Xcode (current stable) on a macOS machine, with an Apple
  Developer Program membership — required for Sign in with Apple and APNs
  capabilities. An App ID / Bundle ID with Sign in with Apple enabled, and
  (for push-triggered wake) Push Notifications + an APNs auth key (.p8).
- **Backend/infra**: a Pulumi CLI install and an Azure subscription (an
  Azure free account is sufficient to start — see
  infrastructure-design.md's Always-free-tier policy), plus the Azure CLI
  (`az login`) for the one-time state-storage bootstrap. Note this piece
  has **no macOS dependency** — Pulumi, the Azure CLI, and the auth
  API/relay code can all be built and deployed from any machine (including
  this one), unlike the iOS app.
- A GitHub repo secret `FAMILY_ALLOWED_EMAILS` holding the real family
  members' allowed email addresses, one per line (see auth-design.md)
  before the allowlist-publish workflow can run.

## Recommended build order
This mirrors ARCHITECTURE.md's roadmap, reframed as a build order (not
something executed in this session):
1. **iOS app scaffold + local todo list** (ios-app-design.md) — no
   networking, no login. Get the data model, recurrence rollover, and UI
   solid and unit-tested first; it's the foundation everything else syncs.
2. **Infrastructure bootstrap + backend** (infrastructure-design.md,
   backend-relay-design.md): the one-time state-storage bootstrap, then the
   Pulumi program for Key Vault + Web PubSub + the Container Apps auth API,
   plus the `/auth/signin` endpoint itself (auth-design.md) — deployable
   and testable with a real Apple ID before wiring the client to it.
3. **Verification CI**: now that both stacks exist, write `scripts/verify.sh`
   (see "Verification" below) and one GitHub Actions workflow on a single
   `macos-latest` runner (it has Xcode already, and can run Bun too) that
   installs Bun and calls `scripts/verify.sh` with no argument as the
   required Lane 2 check on every PR — one workflow, one command, both
   stacks, rather than a separate iOS workflow and a separate backend
   workflow.
4. **Infra deploy CI**: the Pulumi preview/up workflow and the
   allowlist-publish workflow (infrastructure-design.md, auth-design.md)
   — a different concern from verification (it touches real Azure
   resources via OIDC), so its own workflow; doesn't need macOS, `ubuntu-latest`
   is fine.
5. **Sync integration** (sync-protocol-design.md): wire the local todo
   store to the relay — this is where the merge/reconciliation logic from
   step 1's tests gets exercised against the real network path, using the
   `{ type, payload, timestamp }` envelope for every message.
6. **Logout wipe** end-to-end, including disconnecting the live relay
   connection.
7. **Acceptance testing** (acceptance-testing-design.md): the multi-peer
   sync harness and the full UI suite, including the scoped dev-only
   test-auth bypass — this is the point where enough of the app and
   backend exist for "do they actually work together" to be answerable.
8. **Observability** (observability-design.md): OpenTelemetry
   instrumentation on the auth API and relay client code, exported to
   Azure Monitor, plus enabling Azure Web PubSub's own diagnostic settings
   — reasonable to do alongside step 2/3 rather than strictly last, since
   it's cheap to add while the backend is first being built.

## Testing strategy
The highest-value tests are the ones that need no device, simulator, or
network: the `TodoItem`/`RecurringTemplate` merge rule, recurrence-rollover
deterministic-ID logic, and `AvatarPlan`'s initials/color computation
(sync-protocol-design.md, ios-app-design.md) are all pure Swift functions
over plain data — write these as fast, plentiful unit tests first (classic
TDD: red, green, refactor), independent of SwiftData or WebSocket code.
Reserve slower integration-style tests (actual WebSocket round-trip,
actual SwiftData store, actual `ImageRenderer` rasterization) for a
thinner layer on top.

## Verification — one command across both stacks
This repo is a mixed-language setup (Swift/SwiftUI for iOS,
TypeScript/Bun for the backend and Pulumi — see backend-relay-design.md,
infrastructure-design.md) — so there needs to be exactly **one command**
that verifies the whole thing, rather than a different incantation per
stack someone has to remember. That command is a single script,
`scripts/verify.sh`, with one optional argument:

```
scripts/verify.sh              # runs everything, in order: format-check, lint, build, test
scripts/verify.sh format-check # just the formatter check, both stacks
scripts/verify.sh lint         # just lint, both stacks
scripts/verify.sh build        # just build, both stacks
scripts/verify.sh test         # just the unit suite, both stacks
scripts/verify.sh acceptance   # the slow outer-loop suite only (never part of the no-argument run)
```

One script with a subcommand, not four near-duplicate scripts — per
`development-guidelines.md`'s own "least code that meets the criteria"
principle, the dispatch logic (which stack to run what in) shouldn't be
written twice.

What each stage does, per stack:
- **iOS** (only if `xcodebuild` is actually available — i.e. running on
  macOS with Xcode): `swiftformat --lint source/frontend`, `swiftlint`,
  `xcodebuild build`, `xcodebuild test`, after regenerating the project
  from `source/frontend/project.yml` with XcodeGen. Unit tests run on the
  "iPhone 17" simulator (`IOS_SIM_DESTINATION`); `acceptance` runs on its
  own "FamilySync Acceptance" simulator (`IOS_ACCEPTANCE_DESTINATION`,
  created if missing). Every simulator stage boots the simulator fully
  first and takes a per-simulator lock, so concurrent runs queue instead
  of reinstalling the app under each other; each suite builds into its
  own `DerivedData/<scheme>`. A failed run keeps its result bundle (and,
  for acceptance, a simulator log slice) as
  `artifacts/<suite>/failed-<UTC stamp>.*`, latest three kept.
- **Backend + Pulumi** (TypeScript/Bun, runs on any OS with Bun installed —
  including this orchestration environment, unlike the iOS side):
  `bun x prettier --check .`, `bun x eslint .`, `bun build ...`, `bun test`.

**Graceful degradation, never a silent skip**: if a stack's toolchain
isn't present (e.g. someone runs this on a non-macOS machine), that
stack's checks are skipped with an explicit printed reason — never
silently. The exit code reflects only the checks that actually ran, so a
partial local run can still be useful, but CI (which always has both
toolchains available — see the build order below) is where "did anything
get silently skipped" can never be a question: CI's own run is the one
that counts.

This is the one command: `.craft-code.yml`'s `commands.build/test/lint/
format_check` all point at `scripts/verify.sh <subcommand>`, CI's required
Lane 2 check calls `scripts/verify.sh` with no argument, and
`CONTRIBUTING.md`'s definition of done names it directly, so there's one
thing to run and one thing to point at, not several.

**Scope note**: `scripts/verify.sh` is itself Lane 2 (`CONTRIBUTING.md`) —
it executes. The iOS half exists (increment 1); the backend half prints
"backend: no project yet — skipped" until there is a backend project.

## Open questions deferred to the implementer
- **Cloud provider is decided: Azure**, Container Apps (auth API) + Web
  PubSub (relay) + Key Vault (allowlist) — see backend-relay-design.md's
  "Decision: Azure" section and infrastructure-design.md's Always-free-tier
  policy. No longer open.
- **Auth API language/runtime is decided: Bun** (TypeScript/JavaScript)
  as the Container App's base image — see backend-relay-design.md's
  "Decision: Azure" table. This is also why Pulumi's own program uses
  TypeScript (infrastructure-design.md) and the container registry is
  GitHub Container Registry rather than Azure Container Registry
  (infrastructure-design.md's "Container image and registry"). No longer
  open.
- **Azure Web PubSub Free (F1) scope** — confirm at implementation time
  whether the always-free grant is per-resource (so `dev` and `prod` can
  each get their own free instance, infrastructure-design.md's
  "Environments" section) or scoped some other way.
- **OTel SDK compatibility** — Bun's auto-instrumentation compatibility
  and opentelemetry-swift's current feature coverage both need confirming
  at implementation time; see observability-design.md's "SDK maturity"
  section for the fallback (explicit manual spans/metrics) if either
  proves incomplete.
- **The `ALLOW_TEST_AUTH` Pulumi guard** (acceptance-testing-design.md) —
  recommended as a hard-coded check in the Pulumi program itself (refuse
  to wire the enabling env var into any stack not literally named `dev`),
  not yet confirmed as implemented; treat this as a near-non-negotiable
  given what it protects.
- **Exact retention floors/pricing** for Log Analytics Analytics-tier vs.
  Basic Logs, and the current Azure Cost Management budget-alert setup
  (observability-design.md's "Cost and retention") — Azure's own minimums
  and offerings here can shift; confirm current numbers before wiring the
  Pulumi workspace resource's `retentionInDays`.
- **Azure Web PubSub's current diagnostic log categories** (whether
  `MessagingLogs` logs metadata only or has any content-adjacent option)
  — confirm against Azure's current documentation before enabling
  anything beyond `ConnectivityLogs`/metrics; see
  observability-design.md's "Explicit, named boundary on what 'enabling
  diagnostics' means here" and sync-protocol-design.md's "Where
  `full_state` actually lives." When in doubt, leave the category off.
- **SwiftData vs Core Data** for local persistence — either satisfies
  ios-app-design.md; SwiftData is the modern default absent a reason to
  prefer Core Data.
- **End-to-end content encryption** of the `payload` string in `publish`/
  `full_state` envelopes (sync-protocol-design.md) with a family-shared
  key, so even relay-side logs/memory inspection can't reveal todo content.
  Not required for the relay's stated no-persistence guarantee — the
  envelope was deliberately designed so `payload` can become ciphertext
  later with no shape change — but a reasonable hardening step if desired.
- **New-member onboarding is now trivial** and no longer an open question:
  since the allowlist keys on email (auth-design.md), adding a family
  member just means adding their Apple ID email to `FAMILY_ALLOWED_EMAILS`
  *before* they ever sign in — no capture-the-sub-from-a-failed-login dance
  needed, unlike the earlier design.
- **Exact push payload shape** for the silent wake notification
  (sync-protocol-design.md), and whether to implement it in increment 5 or
  defer it — the background-refresh-only path works without it, just with
  weaker overlap odds.
- **One-time Pulumi state-backend bootstrap mechanics**
  (infrastructure-design.md) — manual CLI step vs. a tiny one-off script;
  deliberately left lightweight since it only ever runs once per
  environment.
