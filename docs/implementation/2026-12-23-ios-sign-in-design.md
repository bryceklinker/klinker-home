# iOS Sign in with Apple + Auth Module — Design Note (issue #20)

> **Related feature(s):** [`sign-in-and-access-control.feature`](../features/sign-in-and-access-control.feature)
> **Durable docs updated by this work item:** `auth-design.md`, `ios-app-design.md`, `acceptance-testing-design.md`, `implementation-guidance.md`

## Agreed acceptance criteria

Gating and sign-in
1. Given no stored session, when the app launches, then the sign-in screen is shown and no todo data is visible.
2. Given my email is on the allowlist, when I sign in, then I see the shared todo list.
3. Given my email is not on the allowlist, when I sign in, then I stay on sign-in with a generic message (no reason given) and see no family data.
4. Given the server is unreachable or errors, when I sign in, then I see a "couldn't reach Family Sync, try again" message and stay on sign-in.
5. Given I cancel the Apple sheet, then I stay on sign-in with no error shown.

Session
6. Given a successful sign-in, then the relay token, its expiry and `sub` are stored in the Keychain (not UserDefaults); given an unexpired session, a relaunch shows the list with no prompt.
7. Given a first-ever authorization carrying `fullName`, then it is saved locally against the `sub`; a later sign-in without `fullName` does not overwrite it.

Expiry and re-verification
8. Given a stored session whose token has expired, when the app launches or returns to the foreground, then a verify screen shows instead of the list; the Apple sheet (Face ID / passcode) then `/auth/sign-in` (which re-checks the allowlist) shows the list on success.
9. (a) Given the list is on screen, when the token expires, then the list stays visible and nothing interrupts the user. (b) Given the token has expired, when I attempt any change (add, complete, edit, delete, reorder, any recurring-template change), then the Apple sheet + `/auth/sign-in` runs first, and on success my change is applied without redoing it. (c) If I cancel or the network fails, the change is not applied, the list stays, and a network failure shows a retry message.
10. Given re-verification returns 403, then the Keychain session is cleared and the sign-in screen shows.
11. Given re-verification fails on the network, then (on the verify screen) it stays there with a retry; the list is never shown.

Test path and environment
12. The backend gains a test-auth endpoint, reachable only when `ALLOW_TEST_AUTH` is set: it takes `{secret, sub, email}`, skips Apple verification, still applies the allowlist, and issues a normal relay token. Unset → 404; wrong secret → 403.
13. The app's test-auth login path is compiled in only under a UITEST build configuration; Release contains none of it.
14. `scripts/verify.sh acceptance` starts the real Bun API locally with test auth enabled; the new sign-in journeys (approved, rejected, expired re-verify) pass, and the existing journeys pass after signing in.
15. The app target has the `com.apple.developer.applesignin` entitlement.

Out of scope: logout wipe (#21 — until it lands, a 403 sign-out clears the session but leaves local data on disk, hidden behind sign-in), profile cache/avatars (#15/#16), sync (#17).

## Decisions made during intake (and why)

| Decision | Why |
|---|---|
| Acceptance runs against a **local** Bun API started by `verify.sh` | The `dev` stack (#10/#12) isn't deployed; running the real API locally keeps the "real thing, not a code-level double" rule. Swap to `dev` once it exists. |
| **No silent refresh.** An expired relay token is renewed only by re-running the Apple sheet (Face ID / passcode) and `/auth/sign-in` | Apple can't mint a new identity token without showing its sheet, and the family wants the person re-verified (and the allowlist re-checked) before data is shown or changed. Supersedes `auth-design.md`'s old step 5. |
| Expired token **gates opening** the app (launch/foreground) and **gates changes**, but never yanks a list already on screen | Taking the list away mid-read is jarring; viewing already-loaded local data is harmless, changing it isn't. |
| 403 on re-verification = forced sign-out | The person was removed from the allowlist. #21 adds the local wipe. |
| `fullName` captured on first authorization | Apple gives it once per Apple ID + app; dropping it before #15 lands loses it forever. |
| Rejection message is generic; network failure gets its own message | "Couldn't reach the server" reveals nothing about the allowlist; the 403 path must stay uninformative. |

## Architecture

### Backend (TypeScript/Bun) — fits the existing shape, adds one operation
- `packages/models`: `TestSignInRequestSchema` — `{ secret, sub, email, ttlSeconds? }`. Response reuses `SignInResponseSchema`.
- `packages/core/useCases/test-sign-in.ts`: `testSignIn(deps, input)` — constant-time secret compare → normalized-email allowlist check (same `AllowlistSource`) → the same relay-token issuance as `signIn` (extract the shared `issueRelayToken` rather than duplicating it). `ttlSeconds` lets acceptance tests exercise expiry in seconds; it is only honoured on this test path.
- `apps/api`: `config.ts` gains `ALLOW_TEST_AUTH` (`"true"` or absent) and `TEST_AUTH_SECRET` (required when `ALLOW_TEST_AUTH=true`). `server.ts` mounts `createTestAuthController` at `POST /auth/test-sign-in` **only** when enabled; otherwise the route doesn't exist and the existing `NOT_FOUND → 404` handler answers. Rejection = 403, empty body, same as `/auth/sign-in`.
- The Pulumi "only the `dev` stack may set `ALLOW_TEST_AUTH`" hard guard stays with #10, where the stacks are defined.
- No new port: the test path reuses `AllowlistSource` and `SigningKeyProvider`.

### iOS — new `Auth/` module, one seam
```
Domain/AuthSession.swift          pure: { sub, relayToken, expiresAt, displayName? }, isExpired(at:),
                                  inheritingName(from:) — keeps an existing name when the new one is nil (same sub only)
Auth/
  Authenticator.swift             protocol Authenticator { func authenticate() async -> AuthOutcome }
  AuthOutcome.swift               .signedIn(AuthSession) | .rejected | .unreachable | .cancelled
  AppleAuthenticator.swift        ASAuthorizationController (fullName+email scopes) → identityToken
                                  → AuthAPIClient.signIn  (Release/Debug)
  TestAuthenticator.swift         #if UITEST_BUILD only: AuthAPIClient.testSignIn with the identity from
                                  the launch environment (secret never in source)
  AuthAPIClient.swift             URLSession; POST /auth/sign-in and /auth/test-sign-in; 200 → session,
                                  403 → .rejected, transport error / other status → .unreachable
  KeychainSessionStore.swift      one generic-password item (JSON-encoded AuthSession),
                                  kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly; load/save/clear
  AuthModel.swift                 @Observable; state: .signedOut(message?) | .needsVerification(message?) | .signedIn
                                  launch/foreground: session? none → signedOut; expired → needsVerification
                                  signIn(): authenticate → apply outcome
                                  ensureVerified() async -> Bool: valid token → true; else authenticate;
                                  .rejected → clear session, signedOut; .unreachable → false + message
App/AuthConfiguration.swift       base URL: Info.plist `FamilySyncAuthBaseURL` (from build setting
                                  AUTH_BASE_URL); UITEST also accepts launch env FAMILYSYNC_AUTH_BASE_URL
```

**The seam.** `Authenticator` is the one port: it has two genuine implementations (Apple vs. test-auth) and wraps OS UI plus network. `AuthModel` is tested in-process with a scripted `Authenticator` and the **real** Keychain store (a per-test service name, available in the simulator-hosted unit tests). `AuthAPIClient` is tested against a `URLProtocol` stub (the external HTTP seam). `AppleAuthenticator`'s OS-sheet glue is thin and is not unit-tested, because Apple's UI can't be driven. The acceptance suite covers everything around it through `TestAuthenticator`, which is the documented exception in `acceptance-testing-design.md`.

**Gating changes (9b/c).** `AppContext` gains `ensureVerified: () async -> Bool` (live: `AuthModel.ensureVerified`; tests: `{ true }` or scripted). `TodoListModel` and `RecurringTemplatesModel` route every *user* mutation through it inside their existing `perform` choke point, so mutation methods become `async`. `refresh()` (rollover) is system work and is not gated. A failed or cancelled verification returns `false` before the store is touched, so nothing needs rolling back. Concurrent calls share one in-flight verification, so two quick changes after expiry show one Apple sheet. Reorder reads the store *after* verification, so a change applied while the sheet was up isn't overwritten.

**Name capture (7).** As soon as the Apple credential arrives, before the backend answers, `AppleAuthenticator` writes `CapturedName(sub, displayName)` to its own Keychain item (`kSecAttrAccount` "captured-name"). It also puts the name into the session. When saving a session, `AuthModel` picks the name in this order: the new session's name, then the stored session's name for the same sub, then the captured name for the same sub. A 403 clears the session item only. Why: Apple sends `fullName` once, and that first attempt may be rejected (an allowlist not yet updated), offline, or fail its Keychain save. Keying the captured name to the sub keeps it through all three. #21's wipe decides what happens to it. The name moves to #15's profile cache once that exists.

**Composition.** `FamilySyncApp` builds `AuthModel` (with the authenticator chosen by `#if UITEST_BUILD`) next to the existing models. A root `AuthGateView` switches on `AuthModel.state`. `auth.checkSession()` runs before the first frame, and again on `scenePhase == .active` **only after the app was actually in the background** (`list.refresh()` still runs on every `.active`). Why: the Apple sheet and Face ID make the app briefly *inactive*, so re-checking on every `.active` would swap an open list for the verify screen when someone cancels a change (breaking 9c). Checking at background-to-active is also what lets the verify screen settle before it can be tapped. **Privacy cover:** from `.background` until `.active`, a neutral overlay (`privacyCover`) hides the content, so neither the app-switcher snapshot nor the resume transition can show the list. On `.active` the session check runs before the cover lifts, in the same update. Inactive-only trips (the Apple sheet, Control Center) never cover, so 9a and 9c hold. The transition logic is the value type `App/PrivacyCover.swift`. The cover is an overlay rather than a content swap, because a swap would fire `onDisappear` and lose view state. As a result it doesn't hide a sheet already on top, such as New Todo, which holds only the title being typed.

**Double submits and abandoned edits.** Completion sets the value the user chose (`setCompleted(_:to:)`) instead of flipping it, so two taps sharing one verification can't cancel out. Add runs through `Submission`, which refuses a second submit while one is in flight. A title edit still open when the gate swaps the list out (`shouldCommitTitle`, which is false unless `.signedIn`) is dropped rather than raising an unrequested Apple sheet. There are no timers, which is what 9a requires, and no detached background work. Each sign-in `Task` is started by a view action and resolves into `AuthModel.state`, which reports every failure as an outcome.

**Build configuration.** XcodeGen adds a `UITest` configuration, Debug-based with `SWIFT_ACTIVE_COMPILATION_CONDITIONS: UITEST_BUILD`, `AUTH_BASE_URL` empty, and `NSAllowsLocalNetworking`. The acceptance and screenshot schemes test with it. Debug points `AUTH_BASE_URL` at `http://localhost:3000` with local networking allowed. Release's `AUTH_BASE_URL` stays a placeholder until #12 deploys a backend. That's harmless, because Release can't sign anyone in before then anyway. The app target gets `FamilySync.entitlements` containing `com.apple.developer.applesignin: [Default]`. `GENERATE_INFOPLIST_FILE` can't express the ATS dictionary, so each config also points `INFOPLIST_FILE` at a small fragment merged with the generated keys: `Info-LocalNetworking.plist` (Debug, UITest) and `Info.plist` (Release, no ATS exception). All launch-environment overrides (`FAMILYSYNC_STORE_URL` included) are read through `LaunchEnvironment`, which is empty outside `UITEST_BUILD`. The `TestIdentity` parser and `AuthAPIClient.testSignIn`/`TestSignInRequest` compile under `DEBUG` so unit tests can cover them, while `TestAuthenticator`, their only caller, is `UITEST_BUILD`-only. Release contains none of them, and `scripts/verify.sh archive` enforces that: it runs `strings -a` over every file in the Release `.app` and fails on `test-sign-in`, `TestAuthenticator`, `TestSignInRequest` or `FAMILYSYNC_TEST_`. A missing auth base URL surfaces on the existing launch-failure screen (only possible in a UITest launch without the env var).

**verify.sh acceptance and screenshots.** Both UI suites run against the backend, since the screenshot journey signs in too. The script checks `bun` is available, then starts `bun apps/api/src/index.ts` from `source/backend` with these settings:
- per-run `TEST_AUTH_SECRET` and `RELAY_TOKEN_SIGNING_KEY` (random)
- `FAMILY_ID=acceptance-<run>`
- `FAMILY_ALLOWED_EMAILS=approved@acceptance.test`
- `APPLE_AUDIENCE=com.klinker.familysync`
- a free `PORT`, bound with `HOST=127.0.0.1` so the test route never listens on the LAN

It declares the backend ready only when the backend's own log contains `auth-api listening on 127.0.0.1:<port>` and its PID is alive. That proves this process bound the port, so a foreign listener on a raced port can't fake readiness. The host is a single `BACKEND_HOST`, so the bind host, base URL and readiness line can't drift apart. `assert_no_test_auth` behaves the same with errexit on or off, and treats a `strings` failure as a failure. Its positive control is a documented one-shot run against the UITest build product, which does contain the markers; it isn't run every time, because building UITest inside the archive stage would roughly double its cost. It then passes `http://127.0.0.1:<port>`, the secret and the backend log path to the test runner as `TEST_RUNNER_FAMILYSYNC_*`. A `trap` stops the backend on every exit path, and the backend log goes to `artifacts/<suite>/backend-<stamp>.log`, kept on failure. If `bun` is missing locally, the stage skips with a loud notice. When `CI` or `GITHUB_ACTIONS` is set, a missing `bun` **fails** the stage instead, so CI can never go green without running the UI suites. Every `xcodebuild test` runs with test timeouts on: 300 s per test, failing with a spindump instead of holding the simulator lock.

**UI wiring has journeys too.** Acceptance (15 journeys) also proves several pieces of view wiring, each shown failing when its wiring is removed:
- the privacy cover is up while backgrounded and gone after return
- a row's toggle goes Done, then Not done, then Done
- an edit after expiry is saved after exactly one re-verification
- an edit left open when the app returns expired is dropped, and the verify screen shows

`PendingVerifier` and the tests that await held continuations are bounded (an `Issue` after 10,000 yields, plus `.timeLimit(.minutes(1))`), so a regression fails rather than hangs. The test `sub` rejects control characters and U+2028/U+2029, so the issued-token log line can't be forged.

**Re-verification is observable.** On every successful test sign-in the backend logs `test-sign-in issued sub=<sub>` (no secret, token or email). The 9b journey counts those lines for its own sub (1 after sign-in, still 1 after the idle expiry, 2 after the change), so deleting the gate fails it. `ttlSeconds` can only *shorten* a test token: it is clamped to the normal TTL rather than rejected, so a 403 keeps meaning only "not allowed". The server prints a loud `WARNING: ALLOW_TEST_AUTH is enabled` line at startup.

**Signals when it breaks.** Client failures surface as UI states. Acceptance failures keep the backend log plus the existing xcresult and screenshot. The backend logs each issued test token (above) but still doesn't log *why* a sign-in was rejected. That observability gap belongs to #25 and is noted there rather than built here.

## Review outcomes
An adversarial review found no privacy breach. Test-auth leakage, cold-launch gating, 403 handling and change gating all held when traced. Its findings were fixed as described above.

**Deferred, deliberately (not fixed in #20):**
- **Device clock.** Expiry is judged against the device clock, so a clock that is badly wrong shortens or extends sessions. The fix would derive local expiry from receipt time plus the server's TTL.
- **Non-network Apple errors.** `ASAuthorizationError.unknown` and `.notInteractive` (no Apple ID, a missing capability) show the network message.
- **Stale reorder offsets.** `move` re-reads the store after verification, but the drag offsets still refer to the list as it was displayed.
- **Leftover Keychain items.** Acceptance tests leave a per-test Keychain item on the simulator.
- **A refused re-verify save.** `save` deletes the old item before adding the new one. So if the Keychain refuses the renewed session, the expired one is already gone, and the next foreground shows sign-in instead of verify. Both still need the Apple sheet.
- **For #21.** `/auth/sign-in` returns 403 for a bad identity token as well as for an email not on the allowlist. A wipe-on-403 must not wipe on a backend misconfiguration (wrong `APPLE_AUDIENCE`, clock skew).
- **Bun pinning.** `backend-ci` still uses Bun `latest`, while `frontend-ci` pins 1.4.5.

### Considered and left out
- **A backend refresh token (`/auth/refresh`).** It would allow truly silent renewal, but the family wants a person present (Face ID) before data is shown or changed. It would also mean more backend code and a longer-lived credential.
- **Local `LocalAuthentication` re-verify.** It checks only the device owner, not the Apple ID, and doesn't re-check the allowlist.
- **SwiftUI `SignInWithAppleButton`.** It hard-wires Apple's flow into the view, which would block swapping in the test authenticator. Instead, `ASAuthorizationAppleIDButton` is wrapped in a `UIViewRepresentable` whose tap calls `auth.signIn()`. It's still the official Apple button.
- **Gating in views instead of models.** It's less code, but it scatters the check across about 10 call sites, and only acceptance tests could cover it.

## UI

### Component tree
```
FamilySyncApp
└─ AuthGateView                    reads AuthModel.state
   ├─ .signedOut(message)          → SignInView(mode: .signIn)
   ├─ .needsVerification(message)  → SignInView(mode: .verify)
   └─ .signedIn                    → TodoListView (existing; mutations await ensureVerified)
SignInView                         renders only; actions call AuthModel
├─ title / subtitle (per mode)
├─ AppleIDButton (UIViewRepresentable around ASAuthorizationAppleIDButton)
├─ ProgressView while authenticating
└─ message text
```

### State inventory
| View | State | Shows | Identifier |
|---|---|---|---|
| SignInView (.signIn) | idle | "Family Sync" + "Sign in to see your family's list" + Apple button | `signInScreen`, `signInButton` |
| | authenticating | button disabled, spinner | `signingIn` |
| | rejected | "Family Sync couldn't sign you in." (no reason) | `signInMessage` |
| | unreachable | "Couldn't reach Family Sync. Check your connection and try again." | `signInMessage` |
| | cancelled | back to idle, no message | — |
| SignInView (.verify) | idle | "Welcome back" + "Verify it's you to see your family's list" + Apple button | `verifyScreen`, `signInButton` |
| | authenticating / unreachable | as above; button remains the retry | `signingIn`, `signInMessage` |
| | rejected (403) | → `.signedOut` with the generic rejected message | — |
| TodoListView (expired token, change attempted) | verifying | list stays; Apple sheet over it | — |
| | success | change applied as usual | — |
| | cancelled | nothing happens | — |
| | unreachable | existing `ErrorAlert` with the network message | existing alert |
| | rejected | → `.signedOut` | — |

There's no empty or loading state of its own: the gate decision comes synchronously from the Keychain at launch.

### Accessibility
- The Apple button keeps its system label ("Sign in with Apple").
- Each message is posted as an accessibility announcement when it appears.
- Text uses Dynamic Type styles.
- The verify screen's title is a header trait, so VoiceOver lands there first.
