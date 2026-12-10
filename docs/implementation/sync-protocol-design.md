# Peer-to-Peer Sync Protocol Design

> **Related feature(s):** [`peer-to-peer-sync.feature`](../features/peer-to-peer-sync.feature), [`shared-todo-list.feature`](../features/shared-todo-list.feature), [`recurring-todo-set-management.feature`](../features/recurring-todo-set-management.feature), [`member-identification.feature`](../features/member-identification.feature) (profile events)

Transport: **WebSocket** (`wss://`) between each phone and the relay.
The relay (see backend-relay-design.md) is a pure pass-through — it never
stores message content. Everything below is designed around that constraint
and its consequence: a peer only receives an update if it happens to be
connected *at the same time* as whoever published it. The protocol
compensates with a full-state reconciliation handshake on every (re)connect.

## Wire message envelope — one shape for every message
Every message on the wire, both connection-level (auth, presence) and
application-level (publish, reconciliation), uses the **same envelope**:

```jsonc
{
  "type": "string",            // discriminator, see table below
  "payload": "string",         // JSON-encoded string, shape depends on `type`
  "timestamp": "string"        // UTC timestamp, ISO-8601, e.g. "2026-12-10T18:00:00.000Z"
}
```

`payload` is a **string**, not a nested object — the sender
`JSON.stringify`s the type-specific body into it, and the receiver
`JSON.parse`s it based on `type`. Two deliberate reasons for this:
1. Every message on the wire is structurally identical regardless of what
   it carries, which is what "all events that go peer-to-peer need to fit
   this message design" means in practice here.
2. Because `payload` is opaque to the relay (and to this envelope), it's
   straightforward to later swap a plaintext JSON string for an encrypted
   (e.g. base64 ciphertext) string with no change to the envelope or the
   relay's routing logic — see the end-to-end encryption open question in
   implementation-guidance.md.

`timestamp` is the envelope's own "when was this frame sent" clock — it is
NOT the same thing as a `TodoItem`'s `updatedAt` (see ios-app-design.md),
which is the conflict-resolution clock for that item's content and travels
*inside* a `publish`/`full_state` payload, not at the envelope level.

## `type` values and their `payload` shape

| `type`               | Direction | `payload` (parsed) shape |
|----------------------|-----------|---------------------------|
| `auth`               | client → server | `{ "token": "<relay JWT>" }` |
| `auth_ok`            | server → client | `{ "peerId": "p_123", "connectedPeers": ["p_456"] }` |
| `presence`           | server → client | `{ "connectedPeers": ["p_456", "p_789"] }` |
| `publish`            | client ↔ relay (broadcast to other peers in the room) | `{ "senderPeerId": "p_123", "todoItems": [ /* TodoItemDTO[] */ ], "recurringTemplates": [ /* RecurringTemplateDTO[] */ ] }` |
| `request_full_state` | client ↔ relay (broadcast to other peers in the room) | `{ "senderPeerId": "p_123" }` |
| `full_state`         | client ↔ relay (broadcast or targeted back to requester) | `{ "senderPeerId": "p_456", "todoItems": [ /* TodoItemDTO[] */ ], "recurringTemplates": [ /* RecurringTemplateDTO[] */ ] }` |
| `profile`            | client ↔ relay (broadcast to other peers in the room) | `{ "sub": "<their sub>", "displayName": "<captured name>" }` — see auth-design.md "Member profile resolution" |

`auth`/`auth_ok` are connection bootstrapping, not application data, but
still use the same envelope for consistency — the relay doesn't need a
second parser.

An `auth` rejection is the one exception: the server closes the socket with
no frame at all, by design (see auth-design.md — "zero data, no
explanation").

## Connection lifecycle
1. Client opens the WebSocket to the relay.
2. Client sends an `auth` message with its short-lived relay token (issued
   by the auth API after Sign in with Apple — see auth-design.md).
3. Server validates the token (signature, expiry, allowlist claim baked in
   at issuance) and either:
   - Accepts: joins the connection to the room keyed by `familyId`, replies
     `auth_ok`, **or**
   - Rejects: closes the socket immediately with no payload.
4. On `auth_ok`, the client immediately sends `request_full_state` to ask
   whoever else is connected to send their current view, and merges every
   `full_state` it receives using the merge rule below.
5. While connected, the client sends `publish` whenever the user changes
   data, and applies any `publish` it receives from other peers using the
   same merge rule.
6. App-level ping/pong every ~30s to detect a dead connection quickly;
   reconnect with backoff on drop.
7. On logout, disconnect immediately (see ios-app-design.md wipe routine).

`todoItems`/`recurringTemplates` are both optional and independent — a
`publish` only needs to include whichever changed (e.g. checking off a
todo sends only `todoItems`; adding a recurring template sends only
`recurringTemplates`). Both arrays merge via the identical rule below; there
is no special-casing for templates vs. items.

The relay does not interpret the contents of `payload` — it reads only the
outer envelope's `type` to decide routing (see backend-relay-design.md) and
forwards the whole envelope verbatim to other peers in the room.

## Profile events vs. the merge rule
`profile` events are append/overwrite-only against a local
`sub -> displayName` cache (see ios-app-design.md) — there's no
conflict to resolve (a display name has no competing concurrent edits
the way a todo item does), so they skip the merge rule below entirely:
a received `profile` event just upserts that `sub`'s cached name,
keyed by `sub`, no timestamp comparison needed. Re-broadcast your own
`profile` event on every connect (not just the first time you learn your
own name) so peers who were offline for the original capture still
resolve it eventually, same spirit as `request_full_state`/`full_state`
for todo items.

## Merge rule (deterministic, convergent)
Applied identically to every `TodoItemDTO` in `todoItems` AND every
`RecurringTemplateDTO` in `recurringTemplates` found inside a `publish` or
`full_state` payload, each against the local copy of the same type with
the same `id` (the two are separate tables locally — an item and a
template never collide on `id` just because the rule is shared):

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
field set. Apply the identical rule to `RecurringTemplate` updates.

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
at the same time as someone else. Nothing is ever lost from the
*publisher's* device — just delayed until an overlap happens. This was an
explicit privacy-over-latency tradeoff, not an oversight.
