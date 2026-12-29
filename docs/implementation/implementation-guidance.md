# Implementation Guidance

> **Related feature(s):** none directly — this is a handoff/process doc spanning all features.

This repo holds the design/architecture docs, the increment 1 iOS app and
its CI. The infrastructure is still deferred to implementation on other
machines/environments as needed. This doc is the handoff checklist.

## Prerequisites
- **iOS**: Xcode (current stable) on a macOS machine, with an Apple
  Developer Program membership — required for Sign in with Apple and APNs
  capabilities. An App ID / Bundle ID with Sign in with Apple enabled, and
  (for push-triggered wake) Push Notifications + an APNs auth key (.p8).
- **Backend/infra**: a Pulumi CLI install, Node.js (pinned via the
  repo-root `.nvmrc` — Pulumi's `nodejs` language host runs the
  TypeScript program under a real Node process, separate from `bun`'s
  role installing dependencies), and an Azure subscription (an Azure
  free account is sufficient to start — see infrastructure-design.md's
  Always-free-tier policy). The state-storage bootstrap is no longer a
  manual `az login` step a human runs once — it's an idempotent job
  inside `.github/workflows/deploy.yml` (see infrastructure-design.md's
  "The bootstrap chicken-and-egg"), authenticated via OIDC like the rest
  of that workflow. A human still needs an Azure subscription to exist
  and a federated OIDC credential + GitHub Environment **secrets** (not
  Variables — `AZURE_CLIENT_ID`/`AZURE_TENANT_ID`/`AZURE_SUBSCRIPTION_ID`
  must stay out of CI logs and the GitHub UI, which only Secrets, being
  write-only and log-masked, guarantee) configured once per environment
  before the workflow can authenticate — that one-time setup is Azure
  AD/GitHub configuration, not a bootstrap script a human has to
  remember to re-run. Note this piece has **no macOS
  dependency** — Pulumi, Node, the Azure CLI, and the auth API/relay code
  can all be built and deployed from any machine (including this one),
  unlike the iOS app.
- **Bun** on the Mac that runs `scripts/verify.sh acceptance`: the
  acceptance suite runs against a locally started auth API until the
  `dev` stack exists (acceptance-testing-design.md).
- A GitHub repo secret `FAMILY_ALLOWED_EMAILS` holding the real family
  members' allowed email addresses, comma-separated (see auth-design.md)
  before `deploy.yml`'s `storage` stack can publish a real allowlist into
  Key Vault.

## Recommended build order
This mirrors ARCHITECTURE.md's roadmap, reframed as a build order (not
something executed in this session):
1. **iOS app scaffold + local todo list** (ios-app-design.md) — no
   networking, no login. Get the data model, recurrence rollover, and UI
   solid and unit-tested first; it's the foundation everything else syncs.
2. **Infrastructure bootstrap + backend** (infrastructure-design.md,
   backend-relay-design.md): the state-storage bootstrap (now the first
   job of `.github/workflows/deploy.yml`, not a manual step — see
   "Prerequisites" above), then the Pulumi program for Key Vault + Web
   PubSub + the Container Apps auth API, plus the `/auth/sign-in`
   endpoint itself (auth-design.md) — deployable and testable with a
   real Apple ID before wiring the client to it.
3. **Verification CI**: the iOS half exists as the frontend workflow (see
   "Frontend CI" below), which calls `scripts/verify.sh` stages and never
   re-implements them in YAML. The backend half now exists too as its own
   workflow (see "Backend CI" below) rather than a job in the frontend
   one — the backend needs no macOS runner, so it runs on
   `ubuntu-latest` and gains nothing from sharing a job with the iOS
   workflow.
4. **Infra deploy CI**: `.github/workflows/deploy.yml` — the state-backend
   bootstrap job plus the Pulumi preview/up jobs (issues #11, #12; see
   infrastructure-design.md's "CI integration" and
   `pulumi-deploy-workflow-design.md` for the full pipeline design),
   which also publishes the allowlist (auth-design.md) as part of the
   `storage` stack's own `pulumi preview`/`up` — no separate workflow.
   A different concern from verification (it touches real Azure
   resources via OIDC), so its own workflow; doesn't need macOS,
   `ubuntu-latest` is fine. Note the Pulumi program itself (issue #10)
   doesn't exist yet — `deploy.yml`'s pulumi-preview/pulumi-up jobs
   explicitly detect that and skip with a loud warning rather than
   failing or no-op'ing silently, until that program lands at
   `source/backend/infra/`.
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
network: the todo and recurring-template merge rule, recurrence-rollover
deterministic-ID logic, and the avatar initials/color plan
(sync-protocol-design.md, ios-app-design.md) are all pure Swift functions
over plain data — write these as fast, plentiful unit tests first (classic
TDD: red, green, refactor), independent of persistence or WebSocket code.
Reserve slower integration-style tests (actual WebSocket round-trip,
actual on-device store, actual avatar rasterization) for a thinner layer
on top.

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
scripts/verify.sh acceptance   # the slow outer-loop suite only, against a local API it starts (never part of the no-argument run)
scripts/verify.sh screenshots  # App Store screenshots as PNGs (never part of the no-argument run)
scripts/verify.sh archive      # unsigned Release archive for generic/platform=iOS (never part of the no-argument run)
```

One script with a subcommand, not four near-duplicate scripts — per
development-guidelines.md's own "least code that meets the criteria"
principle, the dispatch logic (which stack to run what in) shouldn't be
written twice.

What each stage does, per stack:
- **iOS** (only if `xcodebuild` is actually available — i.e. running on
  macOS with Xcode): the Swift formatter check, Swift lint, build, and
  unit tests, after regenerating the Xcode project from its XcodeGen spec
  (the generated project is not committed). Each suite uses a
  simulator of a fixed name on the newest installed iOS runtime
  (`IOS_SIM_RUNTIME` overrides it; CI pins the runtime that matches its
  Xcode), created if missing. Build and unit tests run on "iPhone 17"
  (`IOS_SIM_DESTINATION` overrides), `acceptance` on "FamilySync
  Acceptance" (`IOS_ACCEPTANCE_DESTINATION`), and `screenshots` on
  "FamilySync Screenshots", an iPhone 17 Pro Max, the 6.9" size App Store
  Connect requires (`IOS_SCREENSHOT_DEVICE_TYPE` or
  `IOS_SCREENSHOT_DESTINATION` override it). Every simulator stage boots the simulator fully
  first and takes a per-simulator lock, so concurrent runs queue instead
  of reinstalling the app under each other; each suite builds into its
  own build folder. A failed run keeps its result bundle (and, for
  acceptance, a simulator log slice), stamped in UTC, latest three kept.
- **`acceptance` and `screenshots` also need Bun.** Until the `dev` stack exists (#10/#12),
  the stage starts the real Bun auth API with test auth enabled and
  per-run secrets, points the UI tests at it, stops it on every exit
  path, and keeps its log when the run fails — see
  acceptance-testing-design.md's "Environment". If `bun` isn't installed,
  those stages are skipped with a loud notice under the
  graceful-degradation rule below, even when Xcode is present. **In CI**
  (`CI` or `GITHUB_ACTIONS` set) a missing `bun` fails those stages
  instead: CI is where a silent skip can never be a question.
- **`archive` enforces the test-auth boundary.** After archiving, it
  scans every file in the Release app and fails if any test-auth marker
  is present, so the test login path can never ship.
- **The script is split by what changes together.** The entry point stays
  `scripts/verify.sh`; the iOS stages, the backend stages and the local
  API lifecycle live in separately sourced pieces, because they change
  for different reasons and a change to one shouldn't mean reading the
  others.
- **Backend** (TypeScript/Bun, runs on any OS with Bun installed —
  including this orchestration environment, unlike the iOS side; only if
  `bun` is actually available): `format-check`, `lint`, `build` and
  `test` each run the matching package script across every backend
  workspace. A type check runs ahead of the bundle under the `build`
  stage because Bun's bundler transpiles without type-checking, so
  bundling alone would let a type error through. `archive` builds both
  deployable apps' (auth API and relay) Docker images —
  the backend's equivalent of the iOS archive stage: the shipping
  artifacts, proved buildable, never part of the no-argument run.
  `acceptance` and `screenshots` run no backend checks of their own; they
  only start the Bun auth API for the UI suites (above). The Pulumi program (infrastructure-design.md) has
  no `verify.sh` stage yet — it has no tests of its own to run this way.

**Graceful degradation, never a silent skip**: if a stack's toolchain
isn't present (e.g. someone runs this on a non-macOS machine, or on a
machine with `bun` but no backend `bun install` yet), that stack's checks
are skipped with an explicit printed reason — never silently. iOS gates
on `xcodebuild`; the backend gates on `bun` plus installed backend
dependencies for format-check/lint/build/test, and on `docker`
specifically for `archive`, since that's what each stage actually needs
— a coarser "is `bun` on PATH" check would either silently skip `archive`
on a Docker-only machine or, worse, run bun against an uninstalled
workspace on any runner that happens to have bun on `PATH` without ever
having installed it (e.g. the iOS workflow's macOS runner). The exit code
reflects only the checks that actually ran, so a partial local run can
still be useful. Each of this repo's two CI workflows (frontend and
backend) only ever has its own stack's toolchain, by construction — the
other stack's checks always degrade there, and that's expected, not a gap
to close: "did anything get silently skipped" is answered by each
workflow's own explicit skip/run messages, not by assuming both
toolchains are present.

This is the one command: the project's craft-code build/test/lint/format
commands all point at `scripts/verify.sh <subcommand>`, CI's required
Lane 2 check calls `scripts/verify.sh` with no argument, and
CONTRIBUTING.md's definition of done names it directly, so there's one
thing to run and one thing to point at, not several.

**`screenshots`** runs a separate UI-test suite so it never slows the
acceptance suite. It reuses the acceptance suite's helpers to seed a
realistic family list through the UI, and captures each screen under a
stable, ordered name: the todo list, adding a repeating todo, a recurring
todo's detail, and managing recurring todos. The stage pins the status
bar to 9:41 with a full battery, then exports those captures from the
result bundle as 1320×2868 PNGs. It fails if none are exported.

**Scope note**: `scripts/verify.sh` is itself Lane 2 (CONTRIBUTING.md) —
it executes. Both halves now exist: the iOS half (increment 1) and the
backend half, which runs real checks rather than printing a skipped
placeholder.

## Frontend CI
Triggers: every pull request, pushes to `main`, and manual dispatch. All
of them are path-filtered to the iOS sources, the verify scripts, the
Swift lint and format settings, and the workflow itself. It runs on
GitHub's `xcode-27` image, because the `macos-26` image tops out at Xcode
26.6. Xcode 27.2 is selected explicitly with `xcode-select`, and the
simulators run on its own iOS 27.2 runtime (`IOS_SIM_RUNTIME`). A first
step fails the job with an error if either is missing. Locally the
project is built with Xcode 27.0; on the runner, Xcode 27.0 with the
image's iOS 27.0 runtime hung on simulator app installs and UI-test
bootstraps. The UI suites use the image's preinstalled simulators: "iPhone
17" for acceptance and "iPhone 18 Pro Max" (6.9", 1320×2868) for
screenshots (`IOS_ACCEPTANCE_DESTINATION`, `IOS_SCREENSHOT_DESTINATION`).
A simulator created during the job took about 25 minutes to install the
app. xcodegen, swiftlint, swiftformat and xcbeautify come from Homebrew.

Three parallel jobs, each one `scripts/verify.sh` call naming its stages in order (`scripts/verify.sh` runs every stage it is given and reports all failures together). Every leg installs a pinned Bun, because the UI suites start the local auth API, and backend changes trigger the workflow too:

| Job | Command | Proves |
| --- | --- | --- |
| Fast checks and release archive | `scripts/verify.sh fast archive` | format-check, lint, build, unit tests (the required Lane 2 check), then the shipping Release configuration archives for devices (unsigned, `CODE_SIGNING_ALLOWED=NO`) |
| Acceptance | `scripts/verify.sh acceptance` | the XCUITest acceptance suite |
| App Store screenshots | `scripts/verify.sh screenshots` | the screenshot journey; PNGs uploaded as the `app-store-screenshots` artifact |

Why this split:
- GitHub has few `xcode-27` runners, and cancels a job that isn't given one within 15 minutes ("not acquired by Runner of type hosted"). That limit is GitHub's and not configurable, so each job is another chance to lose a runner. The archive takes about a minute, so it shares the fast checks' runner rather than requesting its own.
- The two UI suites each get a fresh runner. Run back to back on one runner, acceptance passed but left it with a load average near 580 on 3 CPUs. The screenshot stage's local API then printed nothing for 90 seconds and missed its readiness deadline.

When a run is still cancelled for lack of a runner, re-run the cancelled jobs.

When a job doesn't succeed, its kept results are uploaded per job and
attempt: the failed result bundles, plus a simulator
log slice for the UI suites. A new push cancels the superseded PR run;
every push to `main` keeps its own run, because a release is cut from a
commit with a green run. The workflow's token is read-only (`contents: read`).

**Deliberately out of scope:** signing, uploading to App Store Connect,
and publishing. The archive is unsigned and is not uploaded. The owner
uploads and submits by hand ([the App Store release guide](../app-store-release/README.md)) until an
upload job is designed, which needs App Store Connect API credentials as
secrets.

## Backend CI
Triggers: every pull request, path-filtered to the backend sources, the
verify scripts, and the workflow file itself. Runs on `ubuntu-latest` — the
backend needs no macOS dependency, unlike the iOS side (see
"Prerequisites" above). One job, two `scripts/verify.sh` calls:

| Step | Command | Proves |
| --- | --- | --- |
| `scripts/verify.sh` | `scripts/verify.sh` | format-check, lint, build (incl. typecheck), unit tests across all five backend workspaces (the required Lane 2 check) |
| `scripts/verify.sh archive` | `scripts/verify.sh archive` | both the auth API's and the relay's Docker images actually build |

A single frozen-lockfile `bun install` precedes both, same as the frontend
workflow installs its tools once before any `scripts/verify.sh` call. The workflow's token is
read-only (`contents: read`).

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
  prefer Core Data (increment 1 chose SwiftData).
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
- **Pulumi state-backend bootstrap mechanics — resolved, no longer open**:
  not a manual CLI step or a one-off script a human runs once per
  environment, but an idempotent Azure CLI job
  (`scripts/bootstrap-pulumi-state.sh`) that's the first job of
  `.github/workflows/deploy.yml`, run via OIDC on every deploy-workflow
  invocation — see infrastructure-design.md's "The bootstrap
  chicken-and-egg" and "CI integration" sections. This keeps the backend
  self-healing (a deleted/recreated state storage account repairs itself
  on the next run) rather than depending on someone remembering a
  one-off step.
