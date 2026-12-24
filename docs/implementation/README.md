# Implementation Details

Each doc here describes **how** a feature actually gets built — data
models, wire/message formats, algorithms, cloud services, infrastructure.
This is where the technical decisions and their rationale live; it assumes
the reader already knows *what* the feature needs to do.

Every doc opens with a "Related feature(s)" line pointing back at the
`.feature` file(s) in `../features/` it implements — read that first for
the user-facing behavior this doc is satisfying.

| Doc | Covers |
|---|---|
| `ios-app-design.md` | iOS project layout, data model, recurrence rollover (configurable interval), local persistence, sign-in session states, logout wipe |
| `sync-protocol-design.md` | WebSocket message envelope, merge rule, background wake strategy |
| `auth-design.md` | Sign in with Apple flow, session expiry and re-verification, allowlist pipeline, relay token issuance, dev-only test sign-in |
| `backend-relay-design.md` | Relay/auth API component shape on Azure (Container Apps + Web PubSub + Key Vault) |
| `infrastructure-design.md` | Pulumi IaC design, self-managed state backend, CI integration |
| `implementation-guidance.md` | Prerequisites, build order, testing strategy, open questions |
| `development-guidelines.md` | Linting, code-complexity thresholds, and separation-of-concerns rules (and why each exists) |
| `container-image-security.md` | Docker image build/runtime security rules (non-root user, no Docker socket, no privileged mode, multi-stage builds, etc.) and why each exists |
| `acceptance-testing-design.md` | End-to-end verification that the app and API work together: the multi-peer sync harness, the full UI suite, and the scoped dev-only test-auth bypass for automating Sign-in-with-Apple |
| `observability-design.md` | OpenTelemetry instrumentation plan (signals, alerting, runtime levers, cost/retention) exported to Azure Monitor |
| `backend-project-structure.md` | The backend's apps/packages (core/models/api) monorepo layout, the controller pattern for routes, and why |
| `2026-12-23-ios-sign-in-design.md` | Issue #20 design note: agreed sign-in criteria, intake decisions (no silent refresh, expiry gating, local acceptance backend), the iOS `Auth/` module and backend `/auth/test-sign-in` shape, sign-in UI states |
| `2026-12-23-ios-sign-in-plan.md` | Issue #20 increment plan for Sign in with Apple and the auth module |
