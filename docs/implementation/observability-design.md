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
platform metrics/logs are enabled via Pulumi's diagnostic-settings
resource and flow to Azure Monitor natively; "telemetry for the relay"
means *our* client-/auth-side instrumentation plus *enabling* Web
PubSub's own built-in diagnostics, not hand-instrumenting a service we
don't operate.

**Explicit, named boundary on what "enabling diagnostics" means here** —
this matters specifically because `full_state` frames can carry real
family content (todo items, recurring templates, profile avatars; see
sync-protocol-design.md's "Where `full_state` actually lives"), and Azure
Web PubSub offers more than one diagnostic surface, not all of which stop
at metadata:
- **Enable only `ConnectivityLogs` and the connection/message-count
  metrics** in the Pulumi-managed diagnostic-settings resource
  (`infrastructure-design.md`) — connect/disconnect events, message
  counts and sizes. These never include a message's `payload`.
- **`MessagingLogs`, if ever enabled, must be configured/reviewed to
  confirm it logs message metadata only** (type, size, timing) and not
  body content — confirm this against Azure's current documentation at
  implementation time before turning it on; if there's any doubt, leave
  it off rather than risk it.
- **The Azure portal's Live Trace tool is a manual, human-operated
  debugging feature that can display live message content for
  troubleshooting** — it is never wired into Pulumi, never left running
  unattended, and never configured to persist anything it shows (it
  doesn't have a storage/export destination by default, and none should
  ever be added). Treat turning it on at all as a deliberate, logged,
  temporary debugging action by the admin, not a standing configuration —
  and the content it ever shows is live/ephemeral in the portal UI, not
  something Azure retains afterward either way.
- **Application Insights/OTel never receives `payload` content at all**
  — per the "never log `payload` content" rule above, restated here
  because `full_state` is the specific message type with the most
  content riding in it, and therefore the one most worth being explicit
  about.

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
noisy debug-level detail day to day) rather than for cost-driven sampling
— the short retention floor below is this project's actual cost lever,
not reduced capture.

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
**Decision: retention set to the shortest practical floor everywhere, not
a comfortable-sounding round number.** This project's traffic volume is
tiny, so the real cost-control lever isn't clever sampling — it's not
paying to store data for longer than anyone will plausibly need it, and
having a technical backstop so a misconfiguration can't quietly run up a
bill nobody notices for months.

| Telemetry | Where it lands | Retention setting | Why |
|---|---|---|---|
| Traces, custom metrics, structured logs (everything this project's own OTel instrumentation emits) | The Log Analytics workspace backing Application Insights, **Analytics** table plan | **30 days** — the practical floor for this plan (confirm the exact current minimum on Azure's docs at implementation time; historically it hasn't gone lower than 30). Set explicitly via the workspace's `retentionInDays` Pulumi property — never leave it on whatever the provider's own default is. | 30 days is already within the ingestion-included window for this plan, so there's no cost benefit to going lower even if the platform allowed it — this *is* the floor that matters. |
| Verbose/debug-level logs (only emitted when the runtime-lever above is turned up during troubleshooting) | A separate **Basic Logs** table | **8 days** (confirm current minimum/offering at implementation time) | Basic Logs exist specifically for high-volume, short-lived troubleshooting data at a lower ingestion cost than Analytics logs — exactly this case. Trade-off, stated plainly: Basic Logs have a more limited query experience than Analytics logs (confirm current KQL/alerting restrictions at implementation time) — acceptable here since this tier is for "what just happened," not long-term analysis. |
| Azure platform metrics (the built-in CPU/request/connection metrics Container Apps and Web PubSub emit on their own, independent of our instrumentation) | Azure's own platform metrics store | **Not configurable** — fixed at a platform default (roughly 93 days; confirm current value) | A stated, honest exception rather than something papered over: this isn't under this project's control to shorten. It's also not a cost-control problem in practice — platform metrics at this fixed window aren't separately billed the way Log Analytics ingestion/retention is, so leaving it as-is doesn't work against the goal here. |

**A technical backstop, not just a configured number**: set an **Azure Cost
Management budget/alert** on the resource group (a small threshold, e.g.
a few dollars a month) so a misconfiguration — someone bumping retention
back up, leaving verbose logging on permanently, an instrumentation bug
that floods ingestion — surfaces as a notification, not a surprise bill
discovered months later. Same reasoning as the `ALLOW_TEST_AUTH` Pulumi
guard elsewhere (acceptance-testing-design.md): for something that can
quietly accumulate cost/risk, prefer a cheap automatic check over trusting
everyone to remember to look.

Cardinality discipline still applies regardless of retention length: never
use an unbounded label (a raw email, a todo title, a per-message value) as
a metric dimension — low-cardinality dimensions only (e.g. `result:
allow|deny`, `stack: dev|prod`). A high-cardinality label defeats a short
retention window's cost benefit just as surely as a long retention setting
does, since it's the same ingested-volume problem from a different angle.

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
