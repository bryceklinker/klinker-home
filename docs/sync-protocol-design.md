# Peer-to-Peer Sync Protocol Design

Transport: **WebSocket** (`wss://`) between each phone and the relay.
The relay (see backend-relay-design.md) is a pure pass-through — it never
stores message content. Everything below is designed around that constraint
and its consequence: a peer only receives an update if it happens to be
connected *at the same time* as whoever published it. The protocol
compensates with a full-state reconciliation handshake on every (re)connect.

## Connection lifecycle
1. Client opens the WebSocket to the relay.
2. Client sends `auth` with its short-lived relay token (issued by the auth
   API after Sign in with Apple — see auth-design.md).
3. Server validates the token (signature, expiry, allowlist claim baked in
   at issuance) and either:
   - Accepts: joins the connection to the room keyed by `familyId`, replies
     `auth_ok` with the peer's assigned `peerId` and the list of currently
     connected `peerId`s, **or**
   - Rejects: closes the socket immediately with no payload (see
     auth-design.md — "zero data, no explanation" is intentional).
4. On `auth_ok`, the client immediately sends `request_full_state` to ask
   whoever else is connected to send their current view, and merges every
   `full_state` response it receives using the merge rule below.
5. While connected, the client sends `publish` whenever the user changes
   data, and applies any `publish` it receives from other peers using the
   same merge rule.
6. App-level ping/pong every ~30s to detect a dead connection quickly;
   reconnect with backoff on drop.
7. On logout, disconnect immediately (see ios-app-design.md wipe routine).

## Message types (JSON, one `type` tag per frame)

```jsonc
// client -> server, first message after connecting
{ "type": "auth", "token": "<relay JWT>" }

// server -> client, only on success
{ "type": "auth_ok", "peerId": "p_123", "connectedPeers": ["p_456"] }

// server -> client, informational, whenever room membership changes
{ "type": "presence", "connectedPeers": ["p_456", "p_789"] }

// client -> server -> relayed to every OTHER connected peer in the room
{
  "type": "publish",
  "senderPeerId": "p_123",
  "sentAt": "2026-12-10T18:00:00Z",
  "items": [ /* TodoItemDTO[], see ios-app-design.md TodoItem fields */ ]
}

// client -> server -> relayed to every OTHER connected peer in the room
{ "type": "request_full_state", "senderPeerId": "p_123" }

// client -> server -> relayed to the requester (or broadcast; either works
// since recipients just merge, and merging your own echo is a no-op)
{
  "type": "full_state",
  "senderPeerId": "p_456",
  "items": [ /* TodoItemDTO[] — this peer's entire known todo set */ ]
}
```

The relay does not interpret `items` — it is an opaque array it forwards
verbatim. (Optional hardening: end-to-end encrypt the `items` payload with a
family-shared key so even relay operator logs can't read content; see
"Open questions" in implementation-guidance.md.)

## Merge rule (deterministic, convergent)
Applied to every incoming `TodoItemDTO`, whether from a `publish` or a
`full_state` response, against the local copy with the same `id`:

- No local copy exists → insert the incoming item.
- Local copy exists, `incoming.updatedAt > local.updatedAt` → replace local
  with incoming.
- Local copy exists, `incoming.updatedAt < local.updatedAt` → ignore
  incoming (local already wins).
- Equal timestamps (clock collision) → break the tie deterministically by
  comparing `updatedByPeerId` (e.g. lexicographically greater wins) so every
  peer resolves the collision to the *same* winner independently.

This is last-write-wins at the field-set level (whole item replaced, not
merged field-by-field) — simple, and sufficient for a todo item's small
field set. Apply the identical rule to `WeeklyTemplate` updates.

## Compensating for "no persistence" — background wake strategy
Because an update is lost for any peer that wasn't connected at publish
time, maximize how often phones overlap being connected:
- **Foreground**: keep the WebSocket open and connected while the app is active.
- **Background**: schedule a `BGAppRefreshTask`/`BGProcessingTask` to wake
  periodically, connect briefly, do the `request_full_state` handshake, then
  disconnect. iOS controls actual frequency — treat this as best-effort.
- **Push-triggered wake**: when a peer publishes while other family members
  are offline, have the backend send those peers a **silent APNs push**
  (`content-available: 1`, empty alert) that only says "wake and sync" —
  never the todo content itself, preserving the no-persistence-of-content
  guarantee. The device wakes briefly, connects, and reconciles. This needs
  the backend to hold each member's APNs device token (operational
  metadata, not synced data — see backend-relay-design.md).

## Known tradeoff (by explicit choice — see ARCHITECTURE.md)
If every peer is offline when a change is published, and no peer wakes via
background refresh or push before the publisher also disconnects, that
specific change only becomes visible to others once the publisher is online
at the same time as someone else (their local copy already has the change,
so they'll propagate it on their next shared connection or `full_state`
exchange). Nothing is ever lost from the *publisher's* device — just delayed
until an overlap happens. This was an explicit privacy-over-latency tradeoff,
not an oversight.
