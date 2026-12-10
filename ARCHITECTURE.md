# Family Sync — Project Foundation

> **Scope note:** this repository currently contains design, architecture,
> and implementation guidance only. The orchestration environment used to
> write these docs is Linux and cannot build or run an iOS app — all actual
> implementation happens on a separate macOS machine. Nothing here is a
> build/CI/code deliverable yet; see
> [`docs/implementation/implementation-guidance.md`](docs/implementation/implementation-guidance.md)
> for the handoff checklist.

## Vision
A private, family-only iOS app that keeps shared data in sync across every
family member's iPhone. The first feature is a shared todo list; later
features reuse the same sync/auth foundation.

## Two kinds of docs, deliberately kept separate
- **`docs/features/*.feature`** — Gherkin, user-perspective only: what the
  app needs to do, with no implementation detail. Start here to understand
  intent. See [`docs/features/README.md`](docs/features/README.md).
- **`docs/implementation/*.md`** — the technical design: data models, wire
  formats, algorithms, cloud services, infrastructure. Start here to
  understand how. See
  [`docs/implementation/README.md`](docs/implementation/README.md).

Each side links to the other (every feature file names which
implementation docs realize it; every implementation doc names which
feature(s) it's satisfying) rather than restating the other's content —
keeps each doc focused and lets one change without rewriting the other.

## Platform & key decisions (summary — see the linked docs for the why)
- **iOS only**, native Swift + SwiftUI — no Android target, ever.
- **Peer-to-peer sync** over a cloud relay that is a pure pass-through: it
  never persists message content, even briefly. An explicit
  privacy-over-delivery-guarantee tradeoff, compensated for by full-state
  reconciliation on every reconnect.
  → [`docs/features/shared-todo-list.feature`](docs/features/shared-todo-list.feature),
    [`docs/features/peer-to-peer-sync.feature`](docs/features/peer-to-peer-sync.feature)
  → [`docs/implementation/sync-protocol-design.md`](docs/implementation/sync-protocol-design.md)
- **Sign in with Apple**, gated by an admin-controlled allowlist of
  approved emails. Anyone not on it gets zero data, no explanation.
  → [`docs/features/sign-in-and-access-control.feature`](docs/features/sign-in-and-access-control.feature)
  → [`docs/implementation/auth-design.md`](docs/implementation/auth-design.md)
- **Backend** is minimal and low-ops — an intermediary, never a data store
  for family content. **Azure**: Container Apps (auth API) + Web PubSub
  (relay) + Key Vault (allowlist), chosen and sized to lean on Azure's
  Always Free tier wherever one exists.
  → [`docs/implementation/backend-relay-design.md`](docs/implementation/backend-relay-design.md)
    (component shape, and why Azure over the Cloudflare alternative considered)
  → [`docs/implementation/infrastructure-design.md`](docs/implementation/infrastructure-design.md)
    (stood up via Pulumi, state stored in Azure's own storage — no Pulumi
    Cloud backend — and the Always-free-tier policy in full)
- **Logout wipes local data** immediately and completely on that device.
  → [`docs/features/sign-in-and-access-control.feature`](docs/features/sign-in-and-access-control.feature)
  → [`docs/implementation/ios-app-design.md`](docs/implementation/ios-app-design.md)

## Verification and observability
- **End-to-end**: proving the app and API work together, including the
  one real wrinkle (Apple Sign-In can't be automated like a normal
  dependency) and how that's resolved.
  → [`docs/implementation/acceptance-testing-design.md`](docs/implementation/acceptance-testing-design.md)
- **Telemetry**: OpenTelemetry, exported to Azure Monitor, right-sized for
  family scale rather than enterprise-scale observability.
  → [`docs/implementation/observability-design.md`](docs/implementation/observability-design.md)

## Handoff / Implementation
All build order, prerequisites, testing strategy, and open questions live
in
[`docs/implementation/implementation-guidance.md`](docs/implementation/implementation-guidance.md)
— read that first when picking this up on the macOS machine.

## Change workflow
Docs vs. code/infra changes follow different rules (direct-to-main for
docs, always branch+PR+review for anything with a runtime surface) — see
[`CONTRIBUTING.md`](CONTRIBUTING.md).
