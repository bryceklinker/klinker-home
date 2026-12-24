# Acceptance Testing Design — Proving the App and API Work Together

> **Related feature(s):** [`shared-todo-list.feature`](../features/shared-todo-list.feature), [`peer-to-peer-sync.feature`](../features/peer-to-peer-sync.feature), [`sign-in-and-access-control.feature`](../features/sign-in-and-access-control.feature), [`member-identification.feature`](../features/member-identification.feature) — this is the outer loop that proves all of them together, against a real deployment, not the unit-level proof inner `strict-tdd` increments already give each piece.

## The one real wrinkle: Apple Sign-In can't be driven like a normal dependency
Every other external dependency in this design (the relay, the auth API)
is something this project owns and deploys, so the usual rule — "use the
real thing, or an external deployed fake that speaks the same protocol" —
applies cleanly. Apple's Sign-in-with-Apple UI doesn't fit that pattern:
it's rendered by the OS itself, talks to Apple's own servers, has no test
tenancy, and can't be pointed at a fake identity provider. That's a real
constraint this design has to resolve honestly rather than paper over.

**Decision**: accept a narrowly-scoped, dev-only test-auth path so the
full UI flow — including the login screen — can still be automated,
rather than skipping login automation entirely. This is a deliberate,
acknowledged exception to "the tested build is byte-for-byte what ships,"
justified specifically because Apple's native auth UI is fundamentally
unautomatable, not because it's convenient. The scoping below exists to
keep that exception as narrow as the problem it solves.

## Two layers of automated end-to-end verification

### Layer 1 — multi-peer sync integration suite (XCTest, no UI driving)
An XCTest target that instantiates multiple in-process "virtual peers" —
each one the real `Domain`/`Sync` Swift code (`ios-app-design.md`,
`sync-protocol-design.md`), the same code the real UI calls, just driven
directly rather than through SwiftUI taps. Each peer authenticates (see
"Test identities" below) and connects to the **real deployed `dev`**
relay and auth API over the real network. A test publishes a change from
one peer and asserts the others converge to it, exercising the actual
wire protocol, the actual merge rule, and the actual relay fan-out — the
highest-risk logic in this whole project, proven against the real
backend, not a stand-in.

This intentionally skips the SwiftUI view layer. That's a deliberate,
narrow substitution of the *driving mechanism* (not a code-level double of
any dependency — the network, the relay, the auth API are all real) and
is justified because the view layer's job here is thin, low-risk glue; the
protocol/merge logic underneath it is where real bugs would hide, and
this layer proves exactly that, fast and reliably.

### Layer 2 — full UI acceptance suite (XCUITest)
Launches the real app binary in multiple iOS Simulators and drives real
taps: sign in, see the shared list, add/complete a todo, see it appear on
the other simulator. This is "run what ships" in the fullest sense
*except* for the login step, which uses the test-auth path below instead
of Apple's real servers.

## The test-auth bypass — scoped tightly, documented loudly
- **One additional endpoint on the auth API** (`backend-relay-design.md`),
  shipped in the **same container image** as production (no separate
  build/artifact — "build once, promote the same artifact" still holds).
  It is reachable only when `ALLOW_TEST_AUTH=true`; absent that, the route
  isn't mounted and answers 404. It accepts `{ secret, sub, email,
  ttlSeconds? }` (the pre-shared test secret plus a test identity), skips
  Apple verification entirely, and issues a normal relay token for that
  identity. The full contract is in auth-design.md's "Backend
  `/auth/test-sign-in`".
- **It still applies the allowlist.** Only Apple verification is skipped:
  an `email` not on the allowlist gets the same empty-body 403 as
  `/auth/sign-in`, which is how the rejected-person journey is proven end
  to end rather than only in unit tests. A wrong secret is also a 403.
- **`ttlSeconds` exists to exercise expiry.** It lets a journey get a
  token that expires within seconds, so the verify-screen and
  re-verify-before-a-change journeys run without waiting an hour. It is
  honoured only on this path, and clamped so it can only shorten a token.
- **Re-verification is observable.** Each issued test token logs
  `test-sign-in issued sub=<sub>`. The runner gets the backend log path
  (`FAMILYSYNC_BACKEND_LOG`), and the re-verify journey asserts the count
  for its own sub, so a missing gate fails the journey rather than
  passing silently.
- **`ALLOW_TEST_AUTH` is set only on the `dev` Pulumi stack, never
  `prod`.** Recommend this be a **hard guard in the Pulumi program
  itself** — code that refuses to wire that environment variable into any
  stack whose name isn't literally `dev` — rather than relying on
  discipline alone to never set it in production. This is the same
  "discipline vs. technical enforcement" tradeoff the human chose
  discipline-only for on branch protection; here, given how central
  "only approved people ever get in" is to this app's entire point
  (`auth-design.md`), a cheap, codified guard is worth having. Treat a
  misconfigured `ALLOW_TEST_AUTH` as the single worst possible bug this
  project could ship, and design the guard accordingly. This guard belongs to
  #10, where the stacks are defined; the local API that `verify.sh` starts
  sets `ALLOW_TEST_AUTH` for its own process only.
- **One narrowly-scoped addition to the iOS app**, compiled in only under
  a dedicated build configuration used for UI testing: the `UITest`
  configuration (Debug-based, in `source/frontend/project.yml`), which
  sets the compilation condition `UITEST_BUILD`. Under `#if UITEST_BUILD`,
  `TestAuthenticator` is an alternate login path that calls the test-auth
  endpoint instead of `ASAuthorizationController`. The acceptance and
  screenshot schemes test with `UITest`. This is the one piece of the app
  that genuinely isn't byte-for-byte the Release build; the Release/App
  Store configuration never compiles this path in at all.
- **The test secret** is never hardcoded in the app or the test suite's
  source. Against the local API (see "Environment" below) it is random per
  run; once the `dev` stack exists it is stored in Key Vault (dev stack
  only) and rotated like any other credential.

## Test identities, and why there's nothing to clean up server-side
Each CI run derives its own test identity (e.g. a run-id-based test `sub`
and a dedicated test `familyId`), rather than reusing one fixed test
account — this is the acceptance-testing principle of giving test data an
explicit, unique identity so concurrent or repeated runs can't collide,
applied here as "give the relay room its own identity per run," the same
idea `.craft-code.yml`'s `acceptance_env.project_name` field exists for.

Notably, there is **no server-side state to reset between runs at all** —
a direct, pleasant consequence of the relay's own no-persistence design
(`sync-protocol-design.md`): there's simply nothing stored to clean up.
The only state that can leak between runs is **local** (each simulator's
on-device store). Increment 1 (local-only, no backend yet) handles it
per test instead of per run: each XCUITest launches the app with
`FAMILYSYNC_STORE_URL` pointing at a fresh store file and
`FAMILYSYNC_KEYCHAIN_SERVICE` naming a fresh Keychain service (so no
session leaks between tests; both are honoured only in `UITEST_BUILD`), on a dedicated
"FamilySync Acceptance" simulator that nothing else installs onto (see
`implementation-guidance.md`'s verify contract). Run the suite with the
Mac awake: a host that sleeps mid-run produces "Timed out while
synthesizing event" failures that are not app defects.

## Environment: a local API now, the persistent `dev` stack later
**Until the `dev` stack exists (#10/#12), acceptance runs against a local
Bun API** that `scripts/verify.sh acceptance` (and `screenshots`, whose
journey also signs in) starts and stops itself.
Running the real API locally keeps the "real thing, not a code-level
double" rule while nothing is deployed (decided in issue #20,
`2026-12-23-ios-sign-in-design.md`). The script:
- checks `bun` is available, then starts the API from `source/backend`
  with `ALLOW_TEST_AUTH=true`, a per-run random `TEST_AUTH_SECRET` and
  `RELAY_TOKEN_SIGNING_KEY`, `FAMILY_ID=acceptance-<run>`,
  `FAMILY_ALLOWED_EMAILS=approved@acceptance.test`, a free `PORT`, and
  `HOST=127.0.0.1`;
- waits until the backend's own log reports `auth-api listening on
  127.0.0.1:<port>` with its PID alive (proving this process bound the
  port), then passes `http://127.0.0.1:<port>`, the backend log path and
  the secret to the tests as `TEST_RUNNER_FAMILYSYNC_*` environment
  variables (`xcodebuild` hands them to the test runner with the prefix
  stripped);
- stops the API on every exit path, and keeps the backend log in
  `artifacts/acceptance/` when the run fails.

If `bun` is missing locally, the stage skips with a loud notice, per
`implementation-guidance.md`'s graceful-degradation rule. In CI (`CI` or
`GITHUB_ACTIONS` set) a missing `bun` fails the stage instead, so CI can
never go green without running the UI suites. Every test has a 300 s
timeout, so a hung run fails with a spindump instead of holding the
simulator lock.

Once `dev` is deployed, acceptance swaps to it. Acceptance tests then run
against the `dev` Pulumi stack already planned
(`infrastructure-design.md`'s "Environments" section) rather than standing
up and tearing down fresh infrastructure per run — cheaper and faster,
consistent with the always-free-tier/low-ops bias already established, and
safe specifically *because* per-run namespacing (above) means runs don't
need an isolated environment to avoid colliding with each other.

## Diagnosability — capture by default, not on retry
Per-run, centralized in the test harness/fixture (never per-test opt-in):
- **Application logs** from the auth API and whatever the relay exposes
  (Azure Web PubSub's own diagnostic logs — see `observability-design.md`)
  at debug-equivalent verbosity for the run.
  Against the local API, that's the API's own output, saved as
  `artifacts/acceptance/backend-<stamp>.log` and kept when the run fails.
- **The UI record** for Layer 2: Xcode's test result bundle attachments —
  screenshot on failure, and a session recording if the harness supports
  it — turned on for the run, not behind a retry flag.
- **The failing interaction**: the actual WebSocket frames exchanged
  during the run, logged with secrets/tokens redacted.
- **Run identity**: commit SHA, app build number, backend image tag,
  iOS/Xcode/Simulator versions.

Uploaded as CI artifacts on failure with `if: always()` (so a timed-out or
cancelled run still leaves evidence), named per job/attempt so a re-run
never overwrites the run being investigated, retained long enough to
actually be read. A change that makes a failing run *less* legible is a
regression in its own right, not a tidy-up.

## CI wiring
A third CI workflow, alongside verification CI and infra-deploy CI
(`implementation-guidance.md`): **acceptance CI**, on `macos-latest`
(needs the simulators), required on every PR touching app or backend code.
Routed through the same single-entrypoint philosophy as everything else
here — `scripts/verify.sh acceptance` runs both layers, and
`.craft-code.yml`'s `commands.acceptance` points at it, kept distinct from
`commands.test` (the fast inner-loop suite) since this is deliberately the
slower, outer-loop suite per `craft-code`'s own test/acceptance
distinction.
