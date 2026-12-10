# Family Sync — Project Foundation

> **Scope note:** this repository currently contains design, architecture,
> and implementation guidance only. The orchestration environment used to
> write these docs is Linux and cannot build or run an iOS app — all actual
> implementation happens on a separate macOS machine. Nothing here is a
> build/CI/code deliverable yet; see `docs/implementation-guidance.md` for
> the handoff checklist.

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
- Each phone keeps a full local copy of the synced data, persisted on-device.
- → Full design: [`docs/ios-app-design.md`](docs/ios-app-design.md)

## Peer-to-Peer Sync Model
- Phones publish/subscribe to changes via background processing.
- The cloud component is a **stateless pass-through relay only** — it never
  persists or stores message content, even briefly (explicit
  privacy-over-delivery-guarantee choice). Full-state reconciliation on
  every (re)connect compensates for peers that were offline when a change
  was published.
- → Full protocol design: [`docs/sync-protocol-design.md`](docs/sync-protocol-design.md)

## Auth
- Sign in with Apple only, checked against an admin-controlled allowlist.
  Anyone not on the allowlist gets zero data, with no explanation.
- → Full design: [`docs/auth-design.md`](docs/auth-design.md)

## Backend
- Minimal, low-ops; an intermediary, never a data store for family content.
- → Component design + Cloudflare vs Azure comparison: [`docs/backend-relay-design.md`](docs/backend-relay-design.md)
- → Stood up via Pulumi, with state stored in the cloud provider's own storage (no Pulumi Cloud backend): [`docs/infrastructure-design.md`](docs/infrastructure-design.md)

## Logout Behavior
- Logging out wipes, immediately and completely, on that device: all
  locally synced todo data, cached credentials/Keychain items, and any
  relay connection/session state. See `docs/ios-app-design.md`.

## Handoff / Implementation
All build order, prerequisites, testing strategy, and open questions
deliberately deferred from these design docs live in
[`docs/implementation-guidance.md`](docs/implementation-guidance.md) — read
that first when picking this up on the macOS machine.
