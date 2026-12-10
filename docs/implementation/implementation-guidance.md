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
   networking, no login. Get the data model, weekly rollover, and UI
   solid and unit-tested first; it's the foundation everything else syncs.
2. **CI (iOS)**: GitHub Actions workflow on a `macos-latest` runner running
   `xcodebuild build`/`xcodebuild test` on every PR touching the app.
3. **Infrastructure bootstrap + backend** (infrastructure-design.md,
   backend-relay-design.md): the one-time state-storage bootstrap, then the
   Pulumi program for Key Vault + Web PubSub + the Container Apps auth API,
   plus the `/auth/signin` endpoint itself (auth-design.md) — deployable
   and testable with a real Apple ID before wiring the client to it.
4. **CI (infra)**: the Pulumi preview/up workflow and the allowlist-publish
   workflow (infrastructure-design.md, auth-design.md).
5. **Sync integration** (sync-protocol-design.md): wire the local todo
   store to the relay — this is where the merge/reconciliation logic from
   step 1's tests gets exercised against the real network path, using the
   `{ type, payload, timestamp }` envelope for every message.
6. **Logout wipe** end-to-end, including disconnecting the live relay
   connection.

## Testing strategy
The highest-value tests are the ones that need no device, simulator, or
network: the `TodoItem`/`WeeklyTemplate` merge rule and weekly-rollover
deterministic-ID logic (sync-protocol-design.md, ios-app-design.md) are
pure Swift functions over plain data — write these as fast, plentiful unit
tests first (classic TDD: red, green, refactor), independent of SwiftData
or WebSocket code. Reserve slower integration-style tests (actual
WebSocket round-trip, actual SwiftData store) for a thinner layer on top.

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
