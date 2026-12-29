# iOS Sign in with Apple + Auth Module — Design Note (issue #20)

> **Related feature(s):** [`sign-in-and-access-control.feature`](../features/sign-in-and-access-control.feature)
> **Durable docs updated by this work item:** [auth-design.md](auth-design.md), [ios-app-design.md](ios-app-design.md), [acceptance-testing-design.md](acceptance-testing-design.md), [implementation-guidance.md](implementation-guidance.md)

## Agreed acceptance criteria

Gating and sign-in
1. Given no stored session, when the app launches, then the sign-in screen is shown and no todo data is visible.
2. Given my email is on the allowlist, when I sign in, then I see the shared todo list.
3. Given my email is not on the allowlist, when I sign in, then I stay on sign-in with a generic message (no reason given) and see no family data.
4. Given the server is unreachable or errors, when I sign in, then I see a "couldn't reach Family Sync, try again" message and stay on sign-in.
5. Given I cancel the Apple sheet, then I stay on sign-in with no error shown.

Session
6. Given a successful sign-in, then the relay token, its expiry and `sub` are stored in the Keychain (not UserDefaults); given an unexpired session, a relaunch shows the list with no prompt.
7. Given a first-ever authorization carrying the person's name, then it is saved locally against the `sub`; a later sign-in without a name does not overwrite it.

Expiry and re-verification
8. Given a stored session whose token has expired, when the app launches or returns to the foreground, then a verify screen shows instead of the list; the Apple sheet (Face ID / passcode) then `/auth/sign-in` (which re-checks the allowlist) shows the list on success.
9. (a) Given the list is on screen, when the token expires, then the list stays visible and nothing interrupts the user. (b) Given the token has expired, when I attempt any change (add, complete, edit, delete, reorder, any recurring-template change), then the Apple sheet + `/auth/sign-in` runs first, and on success my change is applied without redoing it. (c) If I cancel or the network fails, the change is not applied, the list stays, and a network failure shows a retry message.
10. Given re-verification returns 403, then the Keychain session is cleared and the sign-in screen shows.
11. Given re-verification fails on the network, then (on the verify screen) it stays there with a retry; the list is never shown.

Test path and environment
12. The backend gains a test-auth endpoint, reachable only when `ALLOW_TEST_AUTH` is set: it takes `{secret, sub, email}`, skips Apple verification, still applies the allowlist, and issues a normal relay token. Unset → 404; wrong secret → 403.
13. The app's test-auth login path is compiled in only under a UITEST build configuration; Release contains none of it.
14. The local acceptance run starts the real Bun API locally with test auth enabled; the new sign-in journeys (approved, rejected, expired re-verify) pass, and the existing journeys pass after signing in.
15. The app has the Sign in with Apple entitlement.

Out of scope: logout wipe (#21 — until it lands, a 403 sign-out clears the session but leaves local data on disk, hidden behind sign-in), profile cache/avatars (#15/#16), sync (#17).

## Decisions made during intake (and why)

| Decision | Why |
|---|---|
| Acceptance runs against a **local** Bun API started by the local verify script | The `dev` stack (#10/#12) isn't deployed; running the real API locally keeps the "real thing, not a code-level double" rule. Swap to `dev` once it exists. |
| **No silent refresh.** An expired relay token is renewed only by re-running the Apple sheet (Face ID / passcode) and `/auth/sign-in` | Apple can't mint a new identity token without showing its sheet, and the family wants the person re-verified (and the allowlist re-checked) before data is shown or changed. Supersedes auth-design.md's old step 5. |
| Expired token **gates opening** the app (launch/foreground) and **gates changes**, but never yanks a list already on screen | Taking the list away mid-read is jarring; viewing already-loaded local data is harmless, changing it isn't. |
| 403 on re-verification = forced sign-out | The person was removed from the allowlist. #21 adds the local wipe. |
| The name Apple shares on first authorization is captured | Apple gives it once per Apple ID + app; dropping it before #15 lands loses it forever. |
| Rejection message is generic; network failure gets its own message | "Couldn't reach the server" reveals nothing about the allowlist; the 403 path must stay uninformative. |

## Architecture

### Backend — fits the existing shape, adds one operation
- A test sign-in request (`{ secret, sub, email, ttlSeconds? }`) joins the shared models; the response is the normal sign-in response.
- The use case compares the secret in constant time, applies the same normalized-email allowlist check, and issues the relay token through the same path as real sign-in (shared, not duplicated). `ttlSeconds` lets acceptance tests exercise expiry in seconds, is honoured only on this path, and can only *shorten* a token: it is clamped rather than rejected, so a 403 keeps meaning only "not allowed".
- Configuration gains `ALLOW_TEST_AUTH` (`"true"` or absent) and `TEST_AUTH_SECRET` (required when enabled). `POST /auth/test-sign-in` is mounted **only** when enabled; otherwise the route doesn't exist and the normal 404 answers. Rejection is 403 with an empty body, same as `/auth/sign-in`. Startup logs a loud warning when test auth is enabled.
- No new port: the test path reuses the allowlist source and signing-key provider. The infrastructure guard ("only the `dev` stack may set `ALLOW_TEST_AUTH`") stays with #10, where stacks are defined.

### iOS — an auth module with one seam
- **Session** is a pure value: subject, relay token, expiry, optional display name. It knows whether it has expired and keeps an existing name when a renewed session (same subject) has none.
- **Authenticator** is the one port, with two genuine implementations: the real Apple flow (Apple sheet, then `/auth/sign-in`) and the test flow (`/auth/test-sign-in` with an identity from the launch environment; the secret is never in source). Outcomes are signed in, rejected (403), unreachable (transport error or other status), or cancelled.
- **Session storage** is a single Keychain item, accessible after first unlock on this device only.
- **The auth model** owns the gate state: signed out (with an optional message), needs verification (with an optional message), or signed in. On launch or foreground: no session means signed out; an expired one means needs verification.
- **Base URL** comes from a per-configuration build setting; UI-test builds can override it from the launch environment.

**Why this seam.** The authenticator wraps OS UI plus network and has two real implementations, so it is the one place a double belongs. The auth model is tested in-process with a scripted authenticator and the **real** Keychain (a per-test service, available in simulator-hosted unit tests). The HTTP client is tested against a stubbed transport (the external seam). The Apple-sheet glue is thin and isn't unit-tested, because Apple's UI can't be driven; acceptance covers everything around it through the test authenticator, the documented exception in acceptance-testing-design.md.

**Gating changes (9b/c).** The app's shared dependencies carry an "ensure verified" capability. The todo and recurring-template models route every *user* mutation through it at the single point every change already passes through, so mutations become asynchronous. Rollover is system work and isn't gated. A failed or cancelled verification returns before the store is touched, so nothing needs rolling back. Concurrent calls share one in-flight verification, so two quick changes after expiry show one Apple sheet. Reorder reads the store *after* verification, so a change applied while the sheet was up isn't overwritten. Gating lives in models rather than views so it sits in one place and unit tests can cover it.

**Name capture (7).** As soon as the Apple credential arrives, before the backend answers, the name is written to its own Keychain item keyed to the subject, and also put into the session. When a session is saved, the name is chosen in this order: the new session's, the stored session's for the same subject, the captured one for the same subject. A 403 clears only the session. Why: Apple sends the name once, and that first attempt may be rejected (an allowlist not yet updated), offline, or fail its Keychain save; keying the captured name to the subject keeps it through all three. A failed capture must not block sign-in. It is also copied into the known-member profile cache as the person's own entry whenever the cache has none, and the Keychain keeps its copy; #21's and #37's wipes decide its fate.

**When the session is checked.** The check runs before the first frame, and again on becoming active **only after the app was actually in the background** (rollover still refreshes on every activation). Why: the Apple sheet and Face ID make the app briefly *inactive*, so re-checking on every activation would swap an open list for the verify screen when someone cancels a change (breaking 9c). Checking at background-to-active also lets the verify screen settle before it can be tapped.

**Privacy cover.** From background until active, a neutral overlay hides the content, so neither the app-switcher snapshot nor the resume transition shows the list. On activation the session check runs before the cover lifts, in the same update. Inactive-only trips (the Apple sheet, Control Center) never cover, so 9a and 9c hold. It is an overlay rather than a content swap because a swap would tear down views and lose their state; as a result it doesn't hide a sheet already on top, such as New Todo, which holds only the title being typed.

**Double submits and abandoned edits.** Completion sets the value the user chose instead of flipping it, so two taps sharing one verification can't cancel out. Add refuses a second submit while one is in flight, because a submit now waits on verification. A title edit still open when the gate swaps the list out is dropped rather than raising an unrequested Apple sheet. There are no timers, which 9a requires, and no detached background work: each sign-in is started by a view action and resolves into the gate state, which reports every failure as an outcome.

**Build configuration.** A third build configuration, UITest, is Debug plus a compilation condition that turns on the test sign-in path, with local networking allowed; the acceptance and screenshot suites use it. Debug points at a local backend with local networking allowed. Release's backend URL is an unresolvable placeholder until #12 deploys one, so sign-in fails as unreachable rather than calling anyone else's server. The app target carries the Sign in with Apple entitlement. The generated app settings can't express the App Transport Security exception for local networking, so each configuration adds it by hand (with the exception for Debug/UITest, without for Release). All launch-environment overrides are ignored outside UITest builds. The test-identity parsing and test request compile under Debug so unit tests can cover them, while their only caller is UITest-only. Release contains none of it, and the archive stage enforces that by scanning every file in the Release app for test-auth markers. Its positive control is a documented one-off run against the UITest build, not run every time, because building UITest inside the archive stage would roughly double its cost. A missing backend URL surfaces on the existing launch-failure screen (only possible in a UITest launch without the setting).

**Local acceptance and screenshots.** Both UI suites run against the backend, since the screenshot journey signs in too. The verify script starts the real Bun API with a per-run random test secret and signing key, a per-run family, a single approved email, the app's Apple audience, and a free port bound to loopback only, so the test route never listens on the LAN. It declares the backend ready only when the backend's own log shows it listening on that host and port and its process is alive, which proves this process bound the port; a foreign listener on a raced port can't fake readiness. Host, base URL and readiness check come from one value so they can't drift. The backend's address, secret and log location are passed to the test runner; the backend is stopped on every exit path, and its log is kept as a run artifact on failure. Without Bun the stage skips loudly locally, but **fails** under CI, so CI can never go green without running the UI suites. Every UI test run has per-test timeouts that fail with a diagnostic instead of holding the simulator. (The verify script is being split into sourced pieces grouped by what changes together; this behavior is unchanged by that.)

**UI wiring has journeys too.** Acceptance also proves view wiring, each journey shown failing when its wiring is removed: the privacy cover is up while backgrounded and gone after return; a row's toggle goes Done, Not done, Done; an edit after expiry is saved after exactly one re-verification; an edit left open when the app returns expired is dropped and the verify screen shows. Test helpers that await held continuations are bounded, so a regression fails rather than hangs. The test subject rejects control characters and line separators, so the issued-token log line can't be forged.

**Re-verification is observable.** On every successful test sign-in the backend logs that a token was issued for the subject (no secret, token or email). The 9b journey counts those entries for its own subject (1 after sign-in, still 1 after idle expiry, 2 after the change), so deleting the gate fails it. Backend logging goes through an injected structured logger (a port in core). Its default writes JSON Lines to the console (timestamp, level, category, message, properties), is configured once at startup, and passes values such as `sub`, host and port as properties; #25 extends it. the journey depends only on the entry being emitted, not on the logging mechanism.

**Signals when it breaks.** Client failures surface as UI states. Acceptance failures keep the backend log plus the existing test result bundle and screenshot. The backend still doesn't log *why* a sign-in was rejected; that observability gap belongs to #25.

## Review outcomes
An adversarial review found no privacy breach. Test-auth leakage, cold-launch gating, 403 handling and change gating all held when traced. Its findings were fixed as described above.

**Deferred, deliberately (not fixed in #20):**
- **Device clock.** Expiry is judged against the device clock, so a clock that is badly wrong shortens or extends sessions. The fix would derive local expiry from receipt time plus the server's TTL.
- **Non-network Apple errors.** Apple's "unknown" and "not interactive" failures (no Apple ID, a missing capability) show the network message.
- **Stale reorder offsets.** Reorder re-reads the store after verification, but the drag offsets still refer to the list as it was displayed.
- **Leftover Keychain items.** Acceptance tests leave a per-test Keychain item on the simulator.
- **A refused re-verify save.** Saving deletes the old item before adding the new one. So if the Keychain refuses the renewed session, the expired one is already gone, and the next foreground shows sign-in instead of verify. Both still need the Apple sheet.
- **For #21.** `/auth/sign-in` returns 403 for a bad identity token as well as for an email not on the allowlist. A wipe-on-403 must not wipe on a backend misconfiguration (wrong Apple audience, clock skew).
- **Bun pinning.** Backend CI still uses the latest Bun, while frontend CI pins a version.

### Considered and left out
- **A backend refresh token (`/auth/refresh`).** It would allow truly silent renewal, but the family wants a person present (Face ID) before data is shown or changed. It would also mean more backend code and a longer-lived credential.
- **Local device-owner re-verify (Face ID alone).** It checks only the device owner, not the Apple ID, and doesn't re-check the allowlist.
- **The UI framework's all-in-one Sign in with Apple button.** It hard-wires Apple's flow into the screen, which would block swapping in the test authenticator. The official Apple button is wrapped instead, and its tap goes through the auth model.
- **Gating in views instead of models.** It's less code, but it scatters the check across about 10 call sites, and only acceptance tests could cover it.

## UI

### Screens
The root of the app is a gate that switches on the auth state: signed out shows the sign-in screen, needs verification shows the same screen in verify mode, and signed in shows the existing todo list (whose changes await verification). The sign-in screen only renders; its actions go to the auth model. It has a mode-specific title and subtitle, the official Apple button, a progress indicator while authenticating, and a message line.

### State inventory
| Screen | State | Shows |
|---|---|---|
| Sign in | idle | "Family Sync" + "Sign in to see your family's list" + Apple button |
| | authenticating | button disabled, spinner |
| | rejected | "Family Sync couldn't sign you in." (no reason) |
| | unreachable | "Couldn't reach Family Sync. Check your connection and try again." |
| | cancelled | back to idle, no message |
| Verify | idle | "Welcome back" + "Verify it's you to see your family's list" + Apple button |
| | authenticating / unreachable | as above; the button is the retry |
| | rejected (403) | signed out, with the generic rejected message |
| Todo list (expired token, change attempted) | verifying | list stays; Apple sheet over it |
| | success | change applied as usual |
| | cancelled | nothing happens |
| | unreachable | the existing error alert with the network message |
| | rejected | signed out |

There's no empty or loading state of its own: the gate decision comes synchronously from the Keychain at launch.

### Accessibility
- The Apple button keeps its system label ("Sign in with Apple").
- Each message is posted as an accessibility announcement when it appears.
- Text uses Dynamic Type styles.
- The verify screen's title is a header, so VoiceOver lands there first.
