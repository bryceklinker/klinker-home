# Peer-to-Peer Sync Protocol Design

> **Related feature(s):** [`peer-to-peer-sync.feature`](../features/peer-to-peer-sync.feature), [`shared-todo-list.feature`](../features/shared-todo-list.feature), [`recurring-todo-set-management.feature`](../features/recurring-todo-set-management.feature), [`member-identification.feature`](../features/member-identification.feature) (profile events, avatars), [`todo-assignment.feature`](../features/todo-assignment.feature) (assignment is just another synced field)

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
| `auth_ok`            | server → client | `{ "peerId": "p_123", "connectedPeers": ["p_456"] }` — `connectedPeers` is currently always `[]`; see backend-relay-design.md's "Deferred: accurate peer presence" |
| `presence`           | server → client | `{ "connectedPeers": ["p_456", "p_789"] }` |
| `publish`            | client ↔ relay (broadcast to other peers in the room) | `{ "senderPeerId": "p_123", "todoItems": [ /* TodoItemDTO[] */ ], "recurringTemplates": [ /* RecurringTemplateDTO[] */ ] }` |
| `request_full_state` | client ↔ relay (broadcast to other peers in the room) | `{ "senderPeerId": "p_123" }` |
| `full_state`         | client ↔ relay (broadcast or targeted back to requester) | `{ "senderPeerId": "p_456", "todoItems": [ /* TodoItemDTO[] */ ], "recurringTemplates": [ /* RecurringTemplateDTO[] */ ], "profiles": [ /* ProfileDTO[] */ ] }` — see "Where `full_state` actually lives" below |
| `profile`            | client ↔ relay (broadcast to other peers in the room) | one `ProfileDTO`: `{ "sub": "<their sub>", "displayName": "<captured name>", "avatar": "<base64 image, or null>", "updatedAt": "<ISO-8601>", "updatedByPeerId": "<device id>" }` — see auth-design.md "Member profile resolution" |

### Where `full_state` actually lives — created, requested, and never stored in Azure
Worth stating explicitly and precisely, since "full state" could easily
be misread as implying something is holding it somewhere centrally:
**nothing is, and nothing in Azure ever sees it as anything other than an
opaque frame passing through in real time.**

**How it's created** — on demand, client-side, from nothing but what that
one device already has:
1. A `request_full_state` envelope arrives at a peer over its already-open
   WebSocket connection (relayed by Azure Web PubSub — see "How it's
   requested" below).
2. That peer's own device, entirely client-side, reads its own local
   SwiftData store (`ios-app-design.md`) — the same on-device database its
   UI already reads from — and serializes whatever rows are currently
   there into a fresh `TodoItemDTO[]` / `RecurringTemplateDTO[]` /
   `ProfileDTO[]` payload, assembled fresh, in memory, at that exact
   moment. There is no precomputed snapshot sitting anywhere waiting to be
   requested, on the device or anywhere else — it's built new, every time,
   from whatever the device's local store currently contains.
3. That freshly-built payload is wrapped in the standard envelope
   (`{ type: "full_state", payload, timestamp }`) and sent back out over
   the same open WebSocket connection it came in on.
4. Once sent, the responding device keeps no separate record of "the
   `full_state` I just sent" — it's a value computed and handed off, not
   a thing retained afterward; the device's only lasting state remains
   its own SwiftData store, unchanged by having answered the request.

**How it's requested and routed** — through Azure Web PubSub acting as a
pure, stateless message router between two already-authenticated
WebSocket connections it already has open, nothing more:
1. A device sends `request_full_state` over its own connection.
2. Azure Web PubSub's group-broadcast mechanism (the `familyId` room,
   `backend-relay-design.md`) delivers that frame to the *other*
   currently-connected device(s) in the room — a routing operation keyed
   on which connections are in the group, with no inspection of the
   frame's content beyond the outer envelope's `type` field used to
   decide "forward this."
3. Each recipient responds (per "How it's created" above), and Web PubSub
   routes that `full_state` frame back the same way — connection to
   connection, in memory, for the duration of that single relay hop.
4. If no other device happens to be connected at that moment, Web PubSub
   has nothing to route to — there is no queue, no retry, no held frame
   waiting for a connection to appear. The request simply goes unanswered,
   which is the already-accepted tradeoff below, not a gap in this
   particular mechanism.

**Why this is never stored in Azure, specifically** — not as a general
assumption, but because of what Azure Web PubSub's role actually is here:
it is a connection/group router operating on live, already-open
WebSocket connections, the same way it routes `publish` or any other
envelope (`backend-relay-design.md`'s "Relay message handling") — it has
no durable storage product behind this operation at all, nothing to write
a message body into even if it wanted to. The only things that *can*
capture content from this exchange are Azure's optional, separately-
configured observability surfaces layered on top of Web PubSub
(diagnostic logs, Application Insights, the portal's Live Trace tool) —
and those are explicitly configured, in `observability-design.md`, to
capture connection/message *metadata* (counts, sizes, types) only, never
message bodies. See `observability-design.md`'s "Signals to emit" section
and `backend-relay-design.md`'s "never log payload content" rule for
exactly where that line is enforced. "The full state" only ever exists as
the sum of whatever's currently sitting in individual phones' local
SwiftData stores, assembled fresh on each request and forgotten by Azure
the instant each relay hop completes — never centrally, and never
persisted.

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
   `full_state` it receives — `todoItems`, `recurringTemplates`, and
   `profiles` alike — using the merge rule below (including, notably,
   recovering its own profile entry if it doesn't already have one; see
   "Recovering your own profile after a re-login" below).
5. **Every login publishes a `profile` event for yourself, unconditionally**
   — this is the step after the `full_state` merge settles, and it always
   runs, whether or not anything about your profile actually changed:
   - If a `displayName`/`avatar` for your own `sub` is already known
     locally at this point (either it survived from before, because this
     device was never logged out, or it was just recovered from a peer's
     `full_state` in step 4), publish it again as-is. Re-publishing
     something unchanged is deliberate, not wasted effort — it's what
     lets any peer who was offline for a while resync against your
     current profile without needing a separate "did anything change"
     check on either side.
   - If no avatar is known yet even after step 4's recovery attempt (a
     genuinely new identity, or step 4 found nothing to recover),
     generate the default initials avatar now (ios-app-design.md's
     "Default avatar generation"), store it locally, and publish that.
   - Either way, this step always ends with exactly one `profile` publish
     per login, carrying whatever is now the locally-known truth.
6. While connected, the client sends `publish` whenever the user changes
   todo/template data, and applies any `publish` it receives from other
   peers using the same merge rule.
7. App-level ping/pong every ~30s to detect a dead connection quickly;
   reconnect with backoff on drop.
8. On logout, disconnect immediately (see ios-app-design.md wipe routine).

`todoItems`/`recurringTemplates` are both optional and independent — a
`publish` only needs to include whichever changed (e.g. checking off a
todo sends only `todoItems`; adding a recurring template sends only
`recurringTemplates`). Both arrays merge via the identical rule below; there
is no special-casing for templates vs. items. Profile data (displayName,
avatar) is never sent via `publish` — it always goes through the
dedicated `profile` message type, kept structurally separate from todo
content.

### Avatar payload size
`ProfileDTO.avatar` is a small, compressed image, not a photo — resize to
a fixed 128x128 pixels and compress (JPEG, quality ~0.6) client-side
before it ever gets embedded in a message, targeting well under 30KB
base64-encoded for a typical image (a generated initials avatar, being
flat color + text, compresses far smaller than that). **Confirm Azure Web
PubSub's current maximum message size for the Free tier at implementation
time** (infrastructure-design.md's Always-free-tier table already flags
its connection/message-count caps as needing the same confirmation) and
keep this target comfortably under it regardless of the exact number —
these are thumbnails by design, not something that should ever approach a
real message-size ceiling.

The relay does not interpret the contents of `payload` — it reads only the
outer envelope's `type` to decide routing (see backend-relay-design.md) and
forwards the whole envelope verbatim to other peers in the room.

## Merge rule (deterministic, convergent) — one rule, three tables
Applied identically to every `TodoItemDTO` in `todoItems`, every
`RecurringTemplateDTO` in `recurringTemplates`, and every `ProfileDTO` in
a `profile` message or a `full_state`'s `profiles` array — each against
the local copy of the same type with the same key (`id` for items/
templates, `sub` for profiles; the three are separate local tables, so
nothing collides just because the rule is shared):

- No local copy exists → insert the incoming item.
- Local copy exists, `incoming.updatedAt > local.updatedAt` → replace local
  with incoming.
- Local copy exists, `incoming.updatedAt < local.updatedAt` → ignore
  incoming (local already wins).
- Equal timestamps (clock collision) → break the tie deterministically by
  comparing `updatedByPeerId` (e.g. lexicographically greater wins) so every
  peer resolves the collision to the *same* winner independently.

This is last-write-wins at the field-set level (whole item replaced, not
merged field-by-field) — simple, and sufficient for a small field set.

**Revision note**: an earlier version of this doc treated `profile`
events as append/overwrite-only, with no conflict to resolve — that
stopped being accurate once `full_state` started bundling a `profiles`
snapshot (below): two different peers can legitimately respond with
different cached data for the same `sub` (e.g. one saw a newer avatar
change than the other), so profile data needs the same `updatedAt`-based
resolution as everything else. One merge rule for all three tables is
also simpler than maintaining a special case for profiles, which is its
own small win.

Exactly when and how often you (re-)publish your own `profile` event is
specified precisely in "Connection lifecycle" step 5 above — the short
version is: every single login, unconditionally, whether or not anything
changed, so peers who were offline for an earlier capture still resolve
it eventually, same spirit as `request_full_state`/`full_state` for todo
items.

## Recovering your own profile after a re-login
Sign in with Apple only hands the app `fullName` on a person's *very
first* authorization ever for this app — never again on subsequent
sign-ins, even for the same Apple ID (see auth-design.md). Logging out
wipes all local data (ios-app-design.md), including the locally-cached
`displayName`/`avatar` for yourself. Put together: without the
`full_state` `profiles` array, a returning family member who logged out
and back in would have no name to generate an avatar from, and would show
up as an unnamed member to the rest of the family (and to themselves)
indefinitely.

The fix is already in the design, not a new mechanism: your own `sub` is
stable across a logout/login cycle (unless the family member actually
revokes the app's access in their Apple ID settings), so on reconnect, the
normal `request_full_state`/`full_state` handshake can recover **your own**
previously-known `displayName`/`avatar` from whichever peer is online and
still has it cached — your own profile is merged via the exact same rule
as anyone else's, including entries for your own `sub`. Only if no peer
currently online ever cached it (e.g. this device is the very first thing
to come online since the account's creation) is there nothing to recover;
see "Default avatar generation" in ios-app-design.md for the fallback in
that specific case.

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
