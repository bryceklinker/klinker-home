# Backend Design — Auth API + Pass-Through Relay

> **Related feature(s):** [`peer-to-peer-sync.feature`](../features/peer-to-peer-sync.feature), [`sign-in-and-access-control.feature`](../features/sign-in-and-access-control.feature)

Deliberately minimal: this backend is an intermediary, never a data store.
It is two small pieces:

1. **Auth API** — stateless HTTPS endpoint, see auth-design.md.
2. **Relay** — a WebSocket connection broker that forwards messages between
   currently-connected peers in the same family, storing nothing.

For how these get stood up (Pulumi, state backend, CI), see
infrastructure-design.md. This doc covers the component shape itself,
compared across the two provider options on the table.

## Decision: Azure
Azure is the chosen cloud provider. The backend is three Azure services:

| Piece | Service | Role |
|---|---|---|
| Auth API | **Azure Container Apps**, running a **Bun**-based container | hosts the stateless `/auth/sign-in` endpoint (auth-design.md) — a plain container, scales to zero when idle. Bun as the runtime decides the auth API's language is TypeScript/JavaScript, which in turn is why Pulumi's own program also uses TypeScript (infrastructure-design.md) — one toolchain for the whole backend+infra side. Code is organized as a small `source/backend/` workspace (apps/packages) rather than one flat package — see `backend-project-structure.md`. |
| Relay / room broker | **Azure Web PubSub** | a managed pub/sub-over-WebSocket service; its "group" concept maps directly onto "a room = a `familyId`" (sync-protocol-design.md) — connection management, group broadcast, and client auth are built in, no custom room-tracking code needed |
| Allowlist secrets manager | **Azure Key Vault** | holds the allowlist (auth-design.md); a managed identity on the Container App gets RBAC read access to the specific secret |

All three, plus the Pulumi state backend storage, are chosen and sized
specifically to lean on Azure's **Always Free** tier wherever one exists —
see "Always-free-tier bias" in infrastructure-design.md for the policy and
exactly which pieces here do and don't have a true always-free SKU.

If push-triggered wake (sync-protocol-design.md) is implemented, the small
amount of per-member APNs-device-token metadata is a good fit for **Azure
Cosmos DB's always-free tier** (a generous free RU/storage allowance,
confirm current limits against Azure's pricing page at implementation
time) rather than Table Storage, since Cosmos DB's free grant is itself an
always-free offer and this is exactly the kind of small key-value data it
exists for.

### Why this shape, for the record
Cloudflare (Workers + Durable Objects + KV) was seriously considered as
the alternative — its Workers+Durable-Objects pairing maps almost 1:1
onto "a room per family holding ephemeral connection state" as one
coherent platform, and its one-platform operational simplicity was a real
point in its favor. Azure was chosen instead; Azure Web PubSub is still a
purpose-built, direct equivalent for the relay specifically (arguably an
even more literal fit than Durable Objects, since it's *literally* a
managed pub/sub-over-WebSocket product), and Azure's native GitHub OIDC
workload identity federation (see infrastructure-design.md) means no
long-lived cloud credential needs to sit in GitHub at all for CI — a real
advantage over Cloudflare's less mature OIDC story at the time this
comparison was made. The tradeoff accepted by choosing Azure: three
separate managed services to provision and wire together (Container
Apps + Web PubSub + Key Vault) instead of Cloudflare's one platform —
more moving parts in the Pulumi program, deliberately accepted.

## What the backend is allowed to persist (and why it's not a violation)
"No data stored in the cloud" (ARCHITECTURE.md) refers to **family
content** — todo items, titles, completion state. The backend may still
hold small pieces of **operational metadata**, none of which is family
content: the allowlist, each member's APNs device token (if implementing
push-triggered wake), and normal operational logs (connection counts,
error rates) — scrub message `payload` contents from any logging; log
envelope `type`/`timestamp`/sender metadata only, never payload content,
and never the relay token or Apple `sub`. See `observability-design.md`
for how this exact rule is expressed through OpenTelemetry once that's
the actual instrumentation mechanism, rather than an ad hoc logging habit.

## Relay message handling
On any envelope (see sync-protocol-design.md for the `{ type, payload,
timestamp }` shape) from a connection in room `familyId`: forward the
envelope verbatim to every *other* connection currently in that same room
(or, for `full_state`, optionally only back to the requester — either
works since recipients just merge, and merging your own echo is a no-op).
The relay reads only the envelope's `type` field to decide routing — it
never parses or stores `payload`, for `full_state` exactly as for every
other message type. `full_state` is the message type carrying the most
content (an entire device's known todo/template/profile state), which is
precisely why it gets its own detailed walk-through — see
sync-protocol-design.md's "Where `full_state` actually lives — created,
requested, and never stored in Azure" for the full creation/routing
sequence and exactly which Azure surfaces could theoretically see this
content versus which ones are configured never to.

## Auth boundary at the relay
Every new WebSocket connection must present a valid relay token (via the
`auth` envelope) before joining a room — validate signature + expiry +
extract `familyId`/`sub` from its claims on connect; reject (close, no
payload) otherwise. The relay trusts the token's claims and does not
re-check the allowlist itself (see auth-design.md).

## Scaling / ops notes
At family scale (a handful of users, infrequent messages), none of this
needs autoscaling tuning, rate limiting beyond basic abuse protection, or
monitoring beyond basic uptime/error-rate alerts. Keep it this simple until
there's a concrete reason not to.
