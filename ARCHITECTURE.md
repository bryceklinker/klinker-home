# Family Sync — Project Foundation

## Vision
A private, family-only iOS app that keeps shared data in sync across every
family member's iPhone. The first feature is a shared todo list; later
features reuse the same sync/auth foundation.

## Feature 1: Shared Todo List
- A recurring set of "normal" todos that resets every week.
- Ad-hoc todos that any family member can add at any time.
- All family members see the same list, kept in sync across their phones.

## Platform & Stack
- iOS only — no Android target, ever (decision: family is all-iPhone).
- Native Swift + SwiftUI (not React Native/Flutter): deepest, least-friction
  access to background processing, Network framework, Keychain, and Sign in
  with Apple — the primitives this app is built on.
- Each phone keeps a full local copy of the synced data, persisted on-device
  (e.g. SwiftData/Core Data or a lightweight on-disk store).

## Peer-to-Peer Sync Model
- Phones publish/subscribe to changes via background processing. When one
  family member changes data, their phone publishes the change; other
  phones' background tasks pick it up and apply it.
- The cloud component is a **stateless pass-through relay only**:
  - It forwards a published update to whichever peers are connected at that
    moment.
  - It **never persists or stores message content**, even briefly — by
    explicit choice, prioritizing privacy over guaranteed delivery.
  - Accepted tradeoff: if a peer isn't connected when an update is
    published, it will not receive that specific update after the fact.
    To compensate, every phone performs a **full-state reconciliation**
    handshake each time it (re)connects to the relay — diffing its local
    copy against whichever peers are currently reachable — rather than
    relying solely on live pushed deltas.

## Auth
- Sign in with Apple is the only login method.
- A small cloud auth API verifies the Apple identity token, then checks it
  against an admin-controlled allowlist of specific family members.
- Anyone not on the allowlist gets **zero data** — no partial response, no
  explanation of why, just a flat rejection.

## Backend
- Deliberately minimal and low-ops; it is a relay/auth intermediary, not a
  data store — no todo content is ever persisted server-side.
- Shape: (a) a Sign-in-with-Apple token verification + allowlist-check auth
  endpoint, and (b) a WebSocket-style connection broker that relays
  publish/subscribe messages between currently-connected peers.
- Hosting: minimal footprint sized for a handful of users; exact provider to
  be finalized during backend design, no strong preference from the owner.

## Logout Behavior
- Logging out wipes, immediately and completely, on that device:
  - All locally synced todo data.
  - Cached credentials / Keychain items.
  - Any relay connection/session state.

## Build & Verification Constraint (important)
- The orchestration/dev environment here is **Linux** — there is no local
  Xcode/macOS toolchain to compile or run the SwiftUI app directly in this
  environment.
- Therefore CI must run on a **macOS GitHub Actions runner** (`macos-latest`)
  running `xcodebuild build`/`xcodebuild test` as the authoritative build
  and test gate for every PR touching the iOS app. "Green" means green CI,
  not a local build — this CI workflow is itself an early deliverable.

## Roadmap (first slice)
1. iOS app scaffold: Xcode project + SwiftUI, local-only todo list (weekly
   recurring + ad-hoc), local persistence — no sync/auth yet.
2. CI: GitHub Actions workflow on `macos-latest` building and testing the
   Xcode project on every PR.
3. Backend: Sign-in-with-Apple verification + allowlist-check auth API.
4. Backend: pass-through relay (no persistence) for publish/subscribe.
5. Sync integration: wire the local todo store to the relay via background
   publish/subscribe, with full-state reconciliation on connect.
6. Logout wipe: full local-data teardown on sign-out.
