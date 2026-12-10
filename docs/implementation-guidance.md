# Implementation Guidance

This repo currently contains design/architecture docs only — no app code,
no CI, no backend. All of that is deliberately deferred to implementation
on a macOS machine (this orchestration environment is Linux and cannot
compile or run Xcode projects). This doc is the handoff checklist.

## Prerequisites on the macOS machine
- Xcode (current stable), with an Apple Developer Program membership —
  required for Sign in with Apple and APNs capabilities (both need real
  entitlements, not just a free Apple ID).
- An App ID / Bundle ID with the **Sign in with Apple** capability enabled,
  and (if implementing push-triggered wake) the **Push Notifications**
  capability + an APNs authentication key (.p8, token-based auth — simpler
  to manage than certificate-based).
- A Cloudflare account (or chosen alternative host from
  backend-relay-design.md) for the auth API + relay.

## Recommended build order
This mirrors ARCHITECTURE.md's roadmap, reframed as a build order for the
other machine (not something executed here):
1. **iOS app scaffold + local todo list** (ios-app-design.md) — no
   networking, no login. Get the data model, weekly rollover, and UI
   solid and unit-tested first; it's the foundation everything else syncs.
2. **CI**: GitHub Actions workflow on a `macos-latest` runner running
   `xcodebuild build`/`xcodebuild test` on every PR — set this up as soon
   as there's a project to build, so every later increment is machine-verified.
3. **Backend**: `/auth/signin` (auth-design.md) deployed and testable with
   a real Apple ID before wiring the client to it.
4. **Backend**: the relay room/broker (backend-relay-design.md).
5. **Sync integration** (sync-protocol-design.md): wire the local todo
   store to the relay — this is where the merge/reconciliation logic from
   step 1's tests gets exercised against the real network path.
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
These are genuinely fine to decide on the macOS machine rather than here —
listed so they aren't forgotten, not because they're unimportant:
- **SwiftData vs Core Data** for local persistence — either satisfies
  ios-app-design.md; SwiftData is the modern default absent a reason to
  prefer Core Data.
- **End-to-end content encryption** of the `items` payload in `publish`/
  `full_state` messages (sync-protocol-design.md) with a family-shared key,
  so even relay-side logs/memory inspection can't reveal todo content.
  Not required for the relay's stated no-persistence guarantee, but a
  reasonable hardening step if desired.
- **New-member onboarding tooling** for capturing a new Apple `sub` and
  adding it to the allowlist (auth-design.md) — a one-off debug endpoint,
  a manual log lookup, or a small admin CLI are all reasonable; pick
  whichever is least friction when it's actually needed.
- **Exact push payload shape** for the silent wake notification
  (sync-protocol-design.md), and whether to implement it in increment 5 or
  defer it — the background-refresh-only path works without it, just with
  weaker overlap odds.
- **Final hosting provider** for the backend if Cloudflare Workers turns
  out to be a poor fit in practice (backend-relay-design.md names Fly.io as
  the fallback).
