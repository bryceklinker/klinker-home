# Auth Design — Sign in with Apple + Allowlist

Goal: only a specific, admin-controlled set of people ever get any data.
Anyone else gets nothing — no partial response, no error that reveals why.

## Client flow (iOS)
1. User taps "Sign in with Apple" → `ASAuthorizationAppleIDProvider` /
   `ASAuthorizationController` flow.
2. On success, the client receives an `identityToken` (a JWT) and Apple's
   stable per-user `user` identifier (the `sub` claim inside that token —
   stable per Apple ID + your Team/App, NOT the email, which may be a
   relayed private-relay address and isn't guaranteed present after the
   first sign-in).
3. Client POSTs `identityToken` to the backend `/auth/signin` endpoint.
4. On success, backend returns a short-lived **relay token** (see below).
   Client stores it in Keychain and uses it to open the sync WebSocket
   (sync-protocol-design.md).
5. Before the relay token expires, the client silently re-runs Sign in with
   Apple (`ASAuthorizationAppleIDProvider.getCredentialState` /
   `performRequests` with `.existingAccount`) to refresh without prompting
   the user again, as long as the Apple credential is still valid.

## Backend `/auth/signin` (stateless HTTPS endpoint)
1. Fetch Apple's public signing keys from
   `https://appleid.apple.com/auth/keys` (cache with normal HTTP caching
   headers; Apple rotates keys infrequently).
2. Verify the `identityToken`: signature against Apple's JWKS, `iss ==
   "https://appleid.apple.com"`, `aud` equals this app's bundle id / Services
   ID, not expired.
3. Extract `sub` from the verified token.
4. Look up `sub` in the **allowlist** (see below). Not present → return a
   generic rejection (e.g. HTTP 403 with an empty body, or just reset the
   connection) — deliberately uninformative.
5. Present → issue a **relay token**: a JWT signed with the backend's own
   key, short-lived (e.g. 1 hour), claims `{ sub: familyMemberId, familyId,
   exp }`. Return `{ relayToken, expiresAt }` to the client.

## Allowlist
A small, admin-maintained list mapping Apple's `sub` → a human
`familyMemberId`/display name, e.g.:
```jsonc
[
  { "sub": "001234.abcd...", "familyMemberId": "bryce",  "displayName": "Bryce" },
  { "sub": "005678.efgh...", "familyMemberId": "spouse", "displayName": "..." }
]
```
Keep this as static config deployed with the backend (env var / small
config file), not a database — it's account metadata the admin edits
directly, not synced todo content, so persisting *this* doesn't violate the
"no data stored in the cloud" principle (which is about family
data/content, not about who's allowed to connect). Adding/removing a family
member means updating this config and redeploying — acceptable at family
scale.

To find a new member's `sub` the first time: have them attempt sign-in once
(it will be rejected), capture the `sub` from backend logs/a one-off debug
endpoint, add it to the allowlist, redeploy. (Exact tooling for this is an
implementer's call — see implementation-guidance.md open questions.)

## Relay token validation (at the WebSocket layer)
The relay (backend-relay-design.md) validates the relay token's signature
and expiry on every new WebSocket connection, and reads `familyId`/`sub`
from its claims to place the connection in the right room — it does **not**
re-check the allowlist itself; allowlist enforcement happens once, at
issuance in `/auth/signin`. If a member must be revoked immediately
(not just blocked from future logins), shorten the relay token TTL rather
than building a revocation list — at family scale, "revoked within an hour"
is an acceptable tradeoff for staying stateless.

## Logout
Logging out is purely client-side (see ios-app-design.md "Keychain / logout
wipe"): drop the local Apple credential state, delete the Keychain-stored
relay token, wipe local data, close the WebSocket. No server-side signout
call is needed since the backend holds no session state beyond the
short-lived relay token itself.
