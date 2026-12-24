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
Azure is the chosen cloud provider. The backend is four Azure services:

| Piece | Service | Role |
|---|---|---|
| Auth API | **Azure Container Apps**, running a **Bun**-based container | hosts the stateless `/auth/sign-in` endpoint (auth-design.md) — a plain container, scales to zero when idle. Bun as the runtime decides the auth API's language is TypeScript/JavaScript, which in turn is why Pulumi's own program also uses TypeScript (infrastructure-design.md) — one toolchain for the whole backend+infra side. Code is organized as a small `source/backend/` workspace (apps/packages) rather than one flat package — see `backend-project-structure.md`. |
| Relay / room broker | **Azure Web PubSub** | a managed pub/sub-over-WebSocket service; its "group" concept maps directly onto "a room = a `familyId`" (sync-protocol-design.md) — connection management, group broadcast, and client auth are built in, no custom room-tracking code needed. Clients open their WebSocket directly against this service, never against `apps/relay` — see "The relay app is an event-handler webhook, not a WebSocket server" below for what `apps/relay` actually is. |
| Relay event handler | **Azure Container Apps**, running a second **Bun**-based container (`apps/relay`) | the webhook Azure Web PubSub calls for connection lifecycle and message events — see below. Same deployable shape as the auth API (plain container, scales to zero), just a second Container App. |
| Allowlist secrets manager | **Azure Key Vault** | holds the allowlist (auth-design.md); a managed identity on the Container App gets RBAC read access to the specific secret |

### The relay app is an event-handler webhook, not a WebSocket server
`source/backend/apps/relay` does not terminate any client WebSocket itself.
Azure Web PubSub owns every client connection directly (that's the point of
"connection management... built in" above); `apps/relay` is a plain HTTP
app — same Elysia-based shape as `apps/api` — that Web PubSub calls back
over HTTP, as **CloudEvents**, for `connect`/`connected`/`disconnected`
system events and for every application message a client sends
(`azure.webpubsub.user.*`). Concretely:
- An `OPTIONS` preflight (carrying a `WebHook-Request-Origin` header) lets
  Azure register the webhook URL as valid; `apps/relay` answers with
  `WebHook-Allowed-Origin: *`, the same handshake Microsoft's own
  `@azure/web-pubsub-express` package implements.
- `connect` is accepted unconditionally — at this point the connection
  hasn't sent its `auth` envelope yet, so `familyId` isn't known and there's
  nothing to validate.
- `connected`/`disconnected` are no-ops: Web PubSub removes a disconnected
  connection from its groups automatically, so there's no cleanup to do.
- Every `azure.webpubsub.user.*` event carries one wire envelope (the same
  `{ type, payload, timestamp }` shape sync-protocol-design.md defines) in
  its body; `apps/relay` parses it, and the routing decision (validate-and-
  join vs. forward-vs-reject) happens in `packages/core`'s
  `handleRelayMessage` use case, with `apps/relay` staying the thin
  event-in/use-case/event-out transform `backend-project-structure.md`
  describes for `apps/api`.
- The webhook's own HTTP response to a message event is always an empty
  200 (or 400 for a malformed request) — it is never used as a reply
  channel. Every actual send to a client (`auth_ok`, a forwarded envelope,
  a close) goes through the Web PubSub REST API instead (via the
  `@azure/web-pubsub` SDK, wrapped by `packages/core`'s `RelayRoomPort`),
  so there is exactly one code path that ever puts bytes on a connection,
  regardless of which event triggered it.
- Dependency choice: `@azure/web-pubsub` (the service-management SDK: group
  membership, send-to-connection/group, close) is a `packages/core`
  dependency, since those operations are the core's infrastructure need
  regardless of what triggers the relay, exactly like
  `AppleJwksHttpClient` living in `packages/core` for the auth API.
  `@azure/web-pubsub-express` is deliberately **not** used — it's Express
  middleware-shaped, and this backend standardized on Elysia; the CloudEvents
  header/body parsing `apps/relay` needs is small enough to write directly
  against the standard `Request`/`Response` Elysia already hands it.
- Authenticity of the webhook call itself relies on the registered endpoint
  being a long, effectively-secret URL plus the `WebHook-Request-Origin`
  preflight above — `apps/relay` does not verify the CloudEvents
  `ce-signature` header (an HMAC over the connection id using the Web
  PubSub access key). This matches `@azure/web-pubsub-express` itself,
  which reads that header into its request context but never checks it.
  This is a deliberate, bounded risk: the webhook transport is operational
  plumbing, not the security boundary — that boundary is the relay JWT
  check below, which runs regardless of how the message reached
  `handleRelayMessage`.

### Single room per deployment
Each deployment of this backend serves exactly one family — `apps/api`'s
own config has a single `FAMILY_ID`, not a list, and every relay token it
ever issues carries that same `familyId` claim. `apps/relay` is configured
with that identical `FAMILY_ID` value, and treats it as the one Web PubSub
group that exists for the deployment's lifetime: `auth` joins a connection
to the group named by the *token's* `familyId` claim (trusting the token,
per auth-design.md's "Relay token validation"), and every later envelope
from that connection is routed by checking whether its connection id is
already a member of that same configured group — using Web PubSub's group
membership itself as the "has this connection authed" signal, so the relay
tracks no additional state of its own. Forwarding excludes the sender via
Web PubSub's own `excludedConnections` broadcast parameter (not a
client-side filter) — one REST call reaches every other member of the
group in a single hop.

### Relay token signing-key sourcing
`apps/relay` reads `RELAY_TOKEN_SIGNING_KEY` from its own environment,
under the identical variable name `apps/api` uses — both processes must
hold the exact same HS256 key material, since one signs and the other
verifies. Provisioning that same secret value into both Container Apps'
environments is a Pulumi/infrastructure concern (infrastructure-design.md),
not addressed in this doc.

### Deferred: accurate peer presence
`auth_ok`'s `connectedPeers` (sync-protocol-design.md) is always returned
as an empty array by this implementation, and no `presence` event is
broadcast when a peer connects or disconnects. Enumerating a Web PubSub
group's live membership accurately on every `auth_ok`, and announcing
membership changes to already-connected peers, is a real feature, but
none of this issue's acceptance criteria require it — it's deliberately
deferred, not an oversight, and can be picked up as a follow-up if member
presence turns out to matter before `request_full_state`/`full_state`
reconciliation alone proves insufficient.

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
