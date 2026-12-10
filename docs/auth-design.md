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
4. Look up `sub` in the **allowlist**, read from the secrets manager (see
   below) — not present → return a generic rejection (e.g. HTTP 403 with an
   empty body) — deliberately uninformative.
5. Present → issue a **relay token**: a JWT signed with the backend's own
   key, short-lived (e.g. 1 hour), claims `{ sub: familyMemberId, familyId,
   exp }`. Return `{ relayToken, expiresAt }` to the client.

## Allowlist: source of truth and delivery pipeline
The allowlist's *authoritative source* is a set of **GitHub Actions
secrets** on this repo (not a file checked into source, since it names real
people's Apple identifiers). A dedicated GitHub Actions workflow turns those
secrets into the file the API actually reads, and lands that file's content
in whichever secrets manager the chosen cloud provider offers — this is a
deploy-time *publish* step, not something the API fetches from GitHub
directly at request time.

Concretely:
1. **GitHub secret(s)**: store the whole allowlist as one repo/environment
   secret, e.g. `FAMILY_ALLOWLIST_JSON`, holding the JSON array described
   below. (A single combined secret is simpler to rotate/manage than one
   secret per member at family scale; split into per-member secrets only if
   that ever becomes awkward.)
   ```jsonc
   [
     { "sub": "001234.abcd...", "familyMemberId": "bryce",  "displayName": "Bryce" },
     { "sub": "005678.efgh...", "familyMemberId": "spouse", "displayName": "..." }
   ]
   ```
2. **Publish workflow** (triggered manually via `workflow_dispatch` whenever
   membership changes — secrets don't themselves trigger workflows): reads
   `FAMILY_ALLOWLIST_JSON`, authenticates to the cloud provider (prefer
   short-lived **OIDC federation**, not long-lived cloud keys stored as
   GitHub secrets — see infrastructure-design.md for which providers
   support this), and writes the JSON **as-is** into the provider's secrets
   manager:
   - **Azure**: `az keyvault secret set --vault-name <vault> --name
     allowlist --value "$FAMILY_ALLOWLIST_JSON"` (Key Vault).
   - **Cloudflare**: write it as an entry in a Workers KV namespace (or
     Cloudflare's Secrets Store product if available at implementation
     time) — Cloudflare Worker *bindings*-style secrets are fixed at
     deploy time and can't be hot-updated independently, so KV/Secrets
     Store is the right fit for "update without redeploying the Worker."
3. **Auth API reads the allowlist from the secrets manager**, not from a
   file baked into its deployment — on each `/auth/signin` request (or
   cached in memory for a short TTL, e.g. 60s, to avoid a secrets-manager
   round trip per login). This means updating who's allowed only requires
   re-running the publish workflow, never a redeploy of the API itself.

This keeps the actual family-member identifiers out of source control
entirely (they only ever live in GitHub secrets and the cloud secrets
manager), while still being fully automated and auditable (every allowlist
change is a workflow run in GitHub's Actions history).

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
