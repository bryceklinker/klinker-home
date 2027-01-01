# Auth Design — Sign in with Apple + Allowlist

> **Related feature(s):** [`sign-in-and-access-control.feature`](../features/sign-in-and-access-control.feature), [`member-identification.feature`](../features/member-identification.feature) (profile resolution)

Goal: only a specific, admin-controlled set of people ever get any data.
Anyone else gets nothing — no partial response, no error that reveals why.

## Client flow (iOS)
1. User taps "Sign in with Apple" and Apple's sign-in sheet runs.
2. On success, the client receives an `identityToken` (a JWT) and Apple's
   stable per-user `user` identifier (the `sub` claim inside that token —
   stable per Apple ID + your Team/App, NOT the email, which may be a
   relayed private-relay address and isn't guaranteed present after the
   first sign-in).
3. Client POSTs `identityToken` to the backend `/auth/sign-in` endpoint.
4. On success, backend returns a short-lived **relay token** (see below).
   Client stores it in Keychain and uses it to open the sync WebSocket
   (sync-protocol-design.md).
5. **There is no silent refresh.** An expired relay token is renewed only
   by re-running the Sign in with Apple sheet (Face ID / passcode) and then
   POSTing the new identity token to `/auth/sign-in` again, which
   re-checks the allowlist. Apple can't mint a new identity token without
   showing its sheet (its credential-state check reports whether the Apple
   ID is still authorized, but returns no token), and the family wants the person
   re-verified, and the allowlist re-checked, before data is shown or
   changed. See "Session expiry and re-verification" below for when the
   client asks.

## Session expiry and re-verification (iOS)
Decided in issue #20 (2026-12-23-ios-sign-in-design.md). The todo list is
local-first and the relay token is only needed for sync, but an expired
token still gates the person, not just the network:
- **Opening the app is gated.** On launch, or on returning to the
  foreground, a stored session whose token has expired shows a verify
  screen instead of the list. The Apple sheet, then `/auth/sign-in`, shows
  the list on success.
- **Every user change is gated.** With an expired token, any change (add,
  complete, edit, delete, reorder, any recurring-template change) runs the
  Apple sheet + `/auth/sign-in` first; on success the change is applied
  without the person redoing it. Cancel or a network failure leaves the
  change unapplied and the list in place.
- **A list already on screen is never taken away.** If the token expires
  while the list is open, nothing interrupts the person. Taking the list
  away mid-read is jarring, and viewing already-loaded local data is
  harmless; changing it isn't.
- **403 on re-verification is a forced sign-out.** The person was removed
  from the allowlist: the client clears the Keychain session and shows the
  sign-in screen. The local data wipe arrives with logout (#21); until
  then that data stays on disk, hidden behind sign-in.
- **A network failure keeps the person gated, with a retry.** On the
  verify screen it stays there with a retry and never shows the list; for
  a gated change, the existing error alert shows the network message. The
  network message is distinct from the rejection message, because
  "couldn't reach the server" reveals nothing about the allowlist, while
  the 403 path stays uninformative.

**Name capture.** On the first authorization, Apple shares the person's
name with the client once per Apple ID + app. The client saves it in the
Keychain session record against the `sub`, and a later sign-in without a
name does not overwrite it. It stays there until the profile cache (#15) takes
it over (see "Member profile resolution" below). Dropping it before #15
lands would lose it forever.

**Considered and rejected:**
- *A backend refresh token (`/auth/refresh`).* It would allow truly silent
  renewal, but the family wants a person present (Face ID) before data is
  shown or changed. It would also mean more backend code and a
  longer-lived credential.
- *Device-owner-only (Face ID) re-verify.* It checks only the device owner,
  not the Apple ID, and doesn't re-check the allowlist.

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

## Backend `/auth/test-sign-in` (dev-only, for acceptance tests)
Apple's sheet can't be automated, so the UI acceptance suite signs in
through this endpoint instead (see acceptance-testing-design.md for why
this exception is accepted and how it's scoped).
- **Exists only when `ALLOW_TEST_AUTH=true`.** Otherwise the route isn't
  mounted and the request gets a 404, like any unknown path.
  `TEST_AUTH_SECRET` is required at startup when test auth is enabled.
- **Request:** `POST /auth/test-sign-in` with
  `{ secret, sub, email, ttlSeconds? }`. The secret is compared in
  constant time.
- **Skips Apple verification, but still applies the allowlist.** The
  normalized `email` is checked against the same allowlist as
  `/auth/sign-in`, which is how the rejected-person journey is proven end
  to end.
- **Issues a normal relay token**, through the same issuance as
  `/auth/sign-in`, and returns the same `{ relayToken, expiresAt }`.
  `ttlSeconds` lets acceptance tests exercise expiry in seconds; it is
  honoured only on this path and can only shorten a token (it is clamped
  to the normal relay-token TTL).
- **Loud when on:** the server logs a startup warning that test auth is
  enabled, and one entry per issued token naming the subject (no secret,
  token or email). Acceptance tests count those entries to prove
  re-verification happened. Backend logging goes through an injected
  structured logger (a port defined in core). The default writes JSON
  Lines to the console (timestamp, level, category, message, properties),
  is configured once at startup, and carries values such as `sub`, host
  and port as properties rather than in the message; richer output comes
  with #25. Tests capture these entries directly instead of scraping
  process output.
- **Rejection:** a wrong secret or an email not on the allowlist gets a
  403 with an empty body, the same as `/auth/sign-in`.

The hard guard that only the `dev` Pulumi stack may set `ALLOW_TEST_AUTH`
belongs to the infrastructure work (#10), where the stacks are defined.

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
flat, comma-separated list of email addresses, e.g.:
```
FAMILY_ALLOWED_EMAILS: mom@icloud.com,dad@example.com,kid@privaterelay.appleid.com
```
No JSON syntax to get wrong, no per-member object shape to maintain — just
a single-line list of email addresses, easy to eyeball and edit directly
in GitHub's secret UI. The GitHub secret **must** be single-line: it
flows unmodified through `deploy.yml`'s plain `pulumi config set --secret`
CLI line (infrastructure-design.md's "CI integration" — a flat `key=value`
line, not YAML), and an embedded newline there would corrupt that line
the same way it would have corrupted the YAML-blob `config-map` mechanism
this one replaced. (`parseAllowlist`,
source/backend/packages/core/src/domain/allowlist.ts, separately splits
on either a comma or a newline once a value has already reached the
backend from Key Vault — that's a parsing-robustness detail for values
already in hand, not a claim that a newline-separated GitHub secret
would survive the deploy path.)

Pipeline (unchanged in spirit from before, simplified in content):
1. **GitHub secret** `FAMILY_ALLOWED_EMAILS` holds the comma-separated
   list, authoritative source, edited directly in GitHub's secret UI (one
   per environment — `dev`/`prod` GitHub Environment secrets).
2. **Published automatically as part of the normal Pulumi deploy**, not a
   separate manually-triggered publish workflow: `.github/workflows/
   deploy.yml`'s `storage` stack threads `FAMILY_ALLOWED_EMAILS` straight
   into the Pulumi program as the `allowedEmails` config value via the
   shared `.github/actions/pulumi-stack-op` composite action's named
   `allowed-emails` input, which sets it with a plain `pulumi config set
   --secret` CLI line — the same mechanism (and the same kind of named,
   self-documenting input) `compute`'s `github-registry-pull-token` input
   uses for `ghcrPullToken` — and the program itself writes it into Key
   Vault as a normal, Pulumi-managed
   `keyvault.Secret` named `allowed-emails`
   (`source/backend/infra/storage/src/key-vault.ts`) — see
   infrastructure-design.md's "CI integration" section. Membership
   changes by updating the `FAMILY_ALLOWED_EMAILS` secret and re-running
   `deploy.yml` (`action=up`) for the affected environment; there is no
   separate `az keyvault secret set` CLI step and no extra Key Vault RBAC
   grant beyond what `pulumi up` already needs, since this secret is
   created through the same management-plane resource type as every
   other secret `storage` manages.
3. **Auth API reads the list from the secrets manager** (cached briefly,
   e.g. 60s TTL) on each `/auth/sign-in` request, normalizes/splits it, and
   checks membership by normalized email — see step 4 above. Updating
   membership only needs `deploy.yml` re-run against `storage`, never a
   full redeploy of `compute` or a code change.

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
  captures the name Apple shares on first sign-in (only given this once,
  ever, per Apple ID + app) and persists it **locally** alongside
  their own `sub` (in the Keychain session record until the profile cache,
  #15, takes it over — see "Session expiry and re-verification" above).
  If this device is a *returning* sign-in after a
  logout (so Apple won't share the name again), the name is instead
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
wipe"): drop the local Apple credential state, delete the Keychain session
record (relay token, expiry, `sub`, captured name), wipe local data, close the WebSocket. No server-side signout
call is needed since the backend holds no session state beyond the
short-lived relay token itself.
