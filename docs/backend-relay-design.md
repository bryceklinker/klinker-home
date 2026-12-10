# Backend Design — Auth API + Pass-Through Relay

Deliberately minimal: this backend is an intermediary, never a data store.
It is two small pieces:

1. **Auth API** — stateless HTTPS endpoint, see auth-design.md.
2. **Relay** — a WebSocket connection broker that forwards messages between
   currently-connected peers in the same family, storing nothing.

## Recommended hosting shape
**Cloudflare Workers + Durable Objects** is the best fit for this exact
shape, and is the recommendation absent a stronger preference:
- A Durable Object instance per `familyId` *is* the "room": it holds the
  in-memory set of currently-connected WebSocket connections for that
  family and relays `publish`/`request_full_state`/`full_state` messages
  between them. No database, no persistence layer — the Durable Object's
  state is exactly the ephemeral connection list the relay needs and
  nothing more, and it naturally sleeps (and its state evaporates) when no
  one's connected.
- The `/auth/signin` endpoint is a plain stateless Worker.
- Minimal cost at family scale (a handful of users, low message volume);
  no servers to patch/manage.

**Alternative**: a small long-running process (Node/Bun/Go) on Fly.io or
similar, holding the same in-memory room state, if avoiding Cloudflare is
preferred. Avoid AWS API Gateway WebSocket + Lambda for this unless there's
an existing AWS preference — Lambda's statelessness forces tracking "who is
connected" in an external store (e.g. DynamoDB) just to know which
connections to fan a message out to, which is more moving parts for no
benefit at this scale.

## What the backend is allowed to persist (and why it's not a violation)
"No data stored in the cloud" (ARCHITECTURE.md) refers to **family
content** — todo items, titles, completion state. The backend may still
hold small pieces of **operational metadata**, none of which is family
content:
- The allowlist (`sub` → familyMemberId) — admin-managed config, not
  user-generated data.
- Each member's current APNs device token, if implementing the
  push-triggered wake from sync-protocol-design.md — needed only to address
  "wake this device," never carries todo content in the push payload
  itself.
- Normal operational logs (connection counts, error rates) — scrub message
  `items` payloads from any logging; log message *types* and metadata
  (sender, size, timestamp) only, never content, both for the stated privacy
  goal and because Apple Sign-In `sub` values and relay tokens shouldn't
  land in logs either.

## Relay message handling
On a `publish` or `request_full_state`/`full_state` message from a
connection in room `familyId`: forward the message verbatim to every
*other* connection currently in that same room. The relay does not parse,
store, or transform `items` — treat it as an opaque payload (Durable
Object/room logic only needs to read the message's `type` field for
routing; see sync-protocol-design.md for the full message contract).

## Auth boundary at the relay
Every new WebSocket connection must present a valid relay token (issued by
`/auth/signin`) before joining a room — validate signature + expiry +
extract `familyId`/`sub` from its claims on connect; reject (close, no
payload) otherwise. The relay trusts the token's claims and does not
re-check the allowlist itself (see auth-design.md).

## Scaling / ops notes
At family scale (a handful of users, infrequent messages), none of this
needs autoscaling tuning, rate limiting beyond basic abuse protection
(Cloudflare's defaults are already generous), or monitoring beyond basic
uptime/error-rate alerts. Keep it this simple until there's a concrete
reason not to.
