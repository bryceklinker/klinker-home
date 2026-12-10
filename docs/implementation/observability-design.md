# Observability Design — OpenTelemetry, Right-Sized for Family Scale

> **Related feature(s):** none directly — this governs what the backend
> and app reveal about their own health, not a user-facing behavior
> itself. See `backend-relay-design.md`'s existing "never log payload
> content" rule — this doc formalizes that same privacy commitment through
> OpenTelemetry's conventions rather than introducing a new policy.

**Decision: OpenTelemetry, wherever the ecosystem genuinely supports it**,
exported to **Azure Monitor / Application Insights** via the OTel
exporter — consistent with this project's established Azure-everywhere and
always-free-tier bias (`infrastructure-design.md`): Azure Monitor has
native OTel support and a free monthly data-ingestion allowance, and it's
one less vendor/account to stand up and secure.

This doc deliberately doesn't import enterprise-scale observability
practice wholesale — a handful of family members generating light traffic
doesn't need the same posture as a real product with real load. Each
section below says where that matters.

## User-facing SLIs, SLOs, and error budget
Formal SLO math is statistically thin at this scale, and one of this
project's own core features — the relay's no-persistence design
(`sync-protocol-design.md`) — means a "slow" sync isn't a bug, it's the
accepted tradeoff. So the SLOs here are deliberately modest and literal:
- **Auth API availability**: can a family member actually sign in when
  they open the app. (Not latency-sensitive at this scale; "did it work"
  is the question that matters.)
- **Relay reachability**: can a device actually establish a connection to
  the relay.

There's no formal error budget gating a ship/no-ship decision here (that
machinery exists for teams shipping continuously against real user load);
the honest point of these two signals is narrower: so a silent total
outage is caught by a dashboard, not by a family member saying "the app's
been broken for a week."

## Signals to emit, and the question each answers
- **Traces**: the auth API's request lifecycle (token verification →
  allowlist check → relay-token issuance) and the relay connection
  lifecycle (connect → auth → room join → disconnect) — answers "where
  did this request/connection spend its time, and exactly where did it
  fail."
- **Metrics**: auth API request counts/latencies/error rates; relay
  connection counts, messages-relayed counts, allowlist-rejection counts;
  and — a direct, useful tie-in — **Container App compute/request usage
  against the Always Free grant** (`infrastructure-design.md`), so
  approaching that ceiling is a signal you see, not a bill you're
  surprised by.
- **Logs**: structured allow/deny decision events (success or rejection
  only — **never the email or `sub` itself in plaintext**, per the
  allowlist's existing "zero data, no explanation" posture; use an opaque,
  non-reversible correlation id instead) and relay connection join/leave/
  error events. **Never log `payload` content** — the exact rule already
  stated in `backend-relay-design.md`, now expressed as an OTel log/span
  attribute policy rather than an ad hoc habit.

Azure Web PubSub itself is a managed service this project doesn't
instrument directly — there's no code of ours running inside it. Its own
platform metrics/logs (connection counts, message counts) are enabled via
Pulumi's diagnostic-settings resource and flow to Azure Monitor natively;
"telemetry for the relay" means *our* client-/auth-side instrumentation
plus *enabling* Web PubSub's own built-in diagnostics, not hand-instrumenting
a service we don't operate.

## Symptom-based alerting
Alert on user-visible symptoms, not every internal exception: the auth
API's error rate or availability dropping, or the relay becoming
unreachable. At this scale, "alerting" reasonably means a single Azure
Monitor alert rule with an action group that emails the admin — not an
on-call/paging system sized for a real incident-response rotation
(`craft-ops:incident-response` exists for that world; this isn't it).

## Runtime levers
Keep log level / trace detail adjustable via a Container App environment
variable update (a fast revision update, no rebuild) rather than hardcoded
— the standard reason this matters (crank up detail during an incident
without a redeploy) still applies even at small scale. What's genuinely
different at this scale: the usual "sample aggressively by default, open
up during an incident" dance is overkill when total traffic is this
light — **100% trace/log capture by default is realistic and affordable
here**, so the lever exists mostly for *log verbosity* (e.g. suppressing
noisy debug-level detail day to day) rather than for cost-driven sampling.

## Health signals for deployment
Out of scope to design in full here (that's `craft-ops:deployment-design`,
not yet done for this project) — noted only as a future dependency: a
basic `/healthz` liveness/readiness signal on the auth API, instrumented
the same way as everything else, is what a future rollout gate would read
if/when a progressive-delivery strategy gets designed.

## Correlation and context
Propagate OTel trace context end to end: the standard `traceparent` header
across the auth API's HTTP call; for the relay's WebSocket connections
(which aren't a single request/response after the handshake), mint a
per-connection correlation id at connect time and thread it through every
log line for that connection's lifetime. **Never use the Apple `sub` or
any todo content as the correlation key** — an opaque, purpose-generated id
only, consistent with the logging rule above.

## Cost and retention
A modest retention window (e.g. 30 days) is more than sufficient for
debugging recent issues at this traffic volume — no reason to accumulate
indefinitely. Cardinality discipline still applies regardless of scale:
never use an unbounded label (a raw email, a todo title, a per-message
value) as a metric dimension — low-cardinality dimensions only (e.g.
`result: allow|deny`, `stack: dev|prod`).

## Ownership
One owner (the admin) for every SLO and alert at this project's current
scale — no RACI matrix needed for a single-maintainer family project.

## SDK maturity — confirm at implementation time
Flagged honestly rather than assumed:
- **Backend (Bun + TypeScript)**: the OpenTelemetry JS SDK is mature, but
  some of its *auto-instrumentation* packages hook into Node internals
  that may not be fully compatible with Bun specifically — confirm at
  implementation time, and fall back to explicit, manually-created
  spans/metrics via the OTel API if an auto-instrumentation package
  doesn't work cleanly on Bun.
- **iOS (Swift)**: the official `opentelemetry-swift` SDK exists and
  covers traces/metrics reasonably; OTel-as-logs on mobile is newer and
  less standardized than on the server side. A realistic near-term target
  is traces/metrics for the sync engine's connection/reconciliation events
  via OTel, rather than assuming full three-pillar parity with the backend
  on day one.
