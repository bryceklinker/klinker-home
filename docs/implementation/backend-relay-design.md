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

## Provider comparison: Cloudflare vs Azure

| Concern | Cloudflare | Azure |
|---|---|---|
| **Relay / room broker** | Workers + **Durable Objects** — one Durable Object instance per `familyId`, holding the in-memory connected-peer set and relaying messages between them. Purpose-built for exactly this "a few stateful rooms" shape; sleeps (and its state evaporates) when empty. | **Azure Web PubSub** — a managed pub/sub-over-WebSocket service with the same "group" concept (a group = a room = a `familyId`). Connection management, message broadcast to a group, and client auth are all built in; no custom room-tracking code needed either. |
| **Auth API** | A plain stateless Worker. | An **Azure Function** (HTTP trigger) or small **Container App** — either works for a single stateless endpoint. |
| **Allowlist secrets manager** | Workers KV namespace (or Cloudflare's Secrets Store product) — see auth-design.md. | **Azure Key Vault** — the natural fit; a managed identity on the Function/Container App gets RBAC read access to the specific secret. |
| **Push-wake metadata (APNs tokens)** | Workers KV namespace. | Azure Table Storage or another Key Vault secret/Cosmos DB item — small key-value need either way. |
| **Pulumi state backend storage** | **Cloudflare R2** (S3-compatible) — see infrastructure-design.md. | **Azure Blob Storage** container — Pulumi has native `azblob://` backend support. |
| **CI → cloud auth from GitHub Actions** | Long-lived **API token** stored as a GitHub secret (Cloudflare doesn't yet have a mainstream GitHub OIDC federation story at the time of writing — verify current support before implementing). | **OIDC workload identity federation** (`azure/login` action with a federated credential) — no long-lived cloud secret needs to sit in GitHub at all. This is a real advantage for Azure if minimizing long-lived credentials matters more than provider familiarity. |
| **Operational overhead** | Very low — Workers/Durable Objects/KV are all fully managed, pay-per-use, no provisioning of compute. | Low, but Web PubSub + Function App + Key Vault is three managed services to provision and wire together instead of one coherent "Workers platform" — slightly more moving parts in the Pulumi program. |
| **Cost at family scale** | Effectively free tier territory for a handful of users and low message volume. | Also cheap at this scale (Web PubSub and Functions both have generous free tiers), but has more separately-billed services. |

**Reading this table**: Cloudflare's Workers+Durable Objects pairing maps
almost 1:1 onto "a room per family holding ephemeral connection state,"
which is why it was the earlier default recommendation — it's one platform
end-to-end. Azure Web PubSub is a legitimate, purpose-built equivalent for
the relay specifically (arguably an even more direct fit, since it's
*literally* a managed pub/sub-over-WebSocket product rather than a
general-purpose stateful-compute primitive repurposed for the job), but
pulling in Key Vault + Functions alongside it means three Azure services
to provision/wire instead of Cloudflare's one platform. Azure's stronger
OIDC story for CI is the other concrete differentiator. Neither is wrong;
this is the full tradeoff for whichever gets picked when implementation
starts (see implementation-guidance.md open questions).

## What the backend is allowed to persist (and why it's not a violation)
"No data stored in the cloud" (ARCHITECTURE.md) refers to **family
content** — todo items, titles, completion state. The backend may still
hold small pieces of **operational metadata**, none of which is family
content: the allowlist, each member's APNs device token (if implementing
push-triggered wake), and normal operational logs (connection counts,
error rates) — scrub message `payload` contents from any logging; log
envelope `type`/`timestamp`/sender metadata only, never payload content,
and never the relay token or Apple `sub`.

## Relay message handling
On any envelope (see sync-protocol-design.md for the `{ type, payload,
timestamp }` shape) from a connection in room `familyId`: forward the
envelope verbatim to every *other* connection currently in that same room
(or, for `full_state`, optionally only back to the requester — either
works since recipients just merge, and merging your own echo is a no-op).
The relay reads only the envelope's `type` field to decide routing — it
never parses or stores `payload`.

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
