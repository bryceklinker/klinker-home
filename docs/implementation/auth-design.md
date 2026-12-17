# Auth Design — Sign in with Apple + Allowlist

> **Related feature(s):** [`sign-in-and-access-control.feature`](../features/sign-in-and-access-control.feature), [`member-identification.feature`](../features/member-identification.feature) (profile resolution)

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
3. Client POSTs `identityToken` to the backend `/auth/sign-in` endpoint.
4. On success, backend returns a short-lived **relay token** (see below).
   Client stores it in Keychain and uses it to open the sync WebSocket
   (sync-protocol-design.md).
5. Before the relay token expires, the client silently re-runs Sign in with
   Apple (`ASAuthorizationAppleIDProvider.getCredentialState` /
   `performRequests` with `.existingAccount`) to refresh without prompting
   the user again, as long as the Apple credential is still valid.

## Backend `/auth/sign-in` (stateless HTTPS endpoint)
1. Fetch Apple's public signing keys from
   `https://appleid.apple.com/auth/keys` (cache with normal HTTP caching
   headers; Apple rotates keys infrequently).
2. Verify the `identityToken`: signature against Apple's JWKS, `iss ==
   "https://appleid.apple.com"`, `aud` equals this app's bundle id / Services
   ID, not expired.
3. Extract both `sub` and `email` from the verified token. Apple includes
   `email` in the identity token on every sign-in (not just the first) as
   long as email scope was requested at authorization — this holds whether
   it's the user's real address or Apple's "Hide My Email" private-relay
   address; either way it's stable and unique per person+app. Normalize
   (lowercase) before comparing.
4. Look up the normalized `email` in the **allowlist**, read from the
   secrets manager (see below) — not present → return a generic rejection
   (e.g. HTTP 403 with an empty body) — deliberately uninformative.
5. Present → issue a **relay token**: a JWT signed with the backend's own
   key, short-lived (e.g. 1 hour), claims `{ sub, familyId, exp }`. Note
   `sub`, not `email`, is what travels forward into the relay token and
   everywhere downstream (relay room membership, message attribution) —
   email is used **only** as the allowlist gate at sign-in; `sub` remains
   the long-term internal identity for the rest of the system, exactly as
   before. Return `{ relayToken, expiresAt }` to the client.

## Allowlist: just a set of emails
The allowlist is deliberately minimal: **a flat set of allowed email
addresses** — the Apple ID (real or private-relay) each family member signs
in with. Nothing else lives in it. In particular, it holds neither `sub`
(not knowable in advance — it only appears once someone actually signs in)
nor `displayName` (Apple only ever hands that to the *client*, once, on a
user's first authorization — the backend never reliably had it, so it
shouldn't have been modeled as allowlist data in the first place; see
"Member profile resolution" below for where names actually come from).

This also fixes the earlier maintainability problem: instead of a JSON
array of multi-field objects, the authoritative GitHub secret is a short,
flat, newline-separated list of email addresses, e.g.:
```
FAMILY_ALLOWED_EMAILS:
mom@icloud.com
dad@example.com
kid@privaterelay.appleid.com
```
No JSON syntax to get wrong, no per-member object shape to maintain — just
email addresses, one per line, each independently easy to eyeball.

Pipeline (unchanged in spirit from before, simplified in content):
1. **GitHub secret** `FAMILY_ALLOWED_EMAILS` holds the newline-separated
   list, authoritative source, edited directly in GitHub's secret UI.
2. **Publish workflow** (`workflow_dispatch`, run whenever membership
   changes): reads the secret, authenticates to the cloud provider (prefer
   OIDC federation over long-lived keys — see infrastructure-design.md),
   and writes the list into the provider's secrets manager:
   `az keyvault secret set --vault-name <vault> --name allowed-emails
   --value "$FAMILY_ALLOWED_EMAILS"` (Azure Key Vault — see
   infrastructure-design.md for the resource and its RBAC wiring).
3. **Auth API reads the list from the secrets manager** (cached briefly,
   e.g. 60s TTL) on each `/auth/sign-in` request, normalizes/splits it, and
   checks membership by normalized email — see step 4 above. Updating
   membership only needs the publish workflow re-run, never a redeploy.

If stronger diff/history/review than GitHub's secret-edit UI is ever
wanted, this flat list is simple enough to additionally manage as a
SOPS-encrypted file in the repo instead of a raw GitHub secret with little
extra complexity — revisit if the plain-secret approach starts to feel
insufficient, but it's no longer the multi-field JSON problem it was.

## Member profile resolution (names and avatars, over P2P — not the backend's job)
Since `displayName` (and now a profile picture) is never reliably
available server-side, this resolution happens entirely peer-to-peer,
fully in keeping with "the cloud never holds family content":
- On a user's first-ever Sign in with Apple on their device, the client
  captures `ASAuthorizationAppleIDCredential.fullName` (only given this
  once, ever, per Apple ID + app) and persists it **locally** alongside
  their own `sub`. If this device is a *returning* sign-in after a
  logout (so Apple won't supply `fullName` again), the name is instead
  recovered from a peer — see sync-protocol-design.md's "Recovering your
  own profile after a re-login."
- Also on login, if no avatar is known yet for this device's own `sub`,
  one is generated on-device from those initials — see ios-app-design.md's
  "Default avatar generation." A later custom photo upload replaces it the
  same way.
- Each time that device connects to the relay, it publishes a `profile`
  event carrying both `displayName` and `avatar` — so every other
  currently- or later-connected peer can learn/cache the mapping.
  Re-publishing on every connect (not just the first time) is what lets
  peers who were offline during the original capture eventually resolve
  it too, consistent with the full-state-reconciliation pattern the rest
  of the sync protocol already uses — see sync-protocol-design.md for the
  message shape and ios-app-design.md for the local cache this populates.
- Until a given peer's `profile` event has been observed, the UI falls
  back to showing something generic (e.g. a short id or "Unknown member",
  with a plain placeholder avatar) rather than blocking on resolution.

## Relay token validation (at the WebSocket layer)
The relay (backend-relay-design.md) validates the relay token's signature
and expiry on every new WebSocket connection, and reads `familyId`/`sub`
from its claims to place the connection in the right room — it does **not**
re-check the allowlist itself; allowlist enforcement happens once, at
issuance in `/auth/sign-in`. If a member must be revoked immediately
(not just blocked from future logins), shorten the relay token TTL rather
than building a revocation list — at family scale, "revoked within an hour"
is an acceptable tradeoff for staying stateless.

## Logout
Logging out is purely client-side (see ios-app-design.md "Keychain / logout
wipe"): drop the local Apple credential state, delete the Keychain-stored
relay token, wipe local data, close the WebSocket. No server-side signout
call is needed since the backend holds no session state beyond the
short-lived relay token itself.
