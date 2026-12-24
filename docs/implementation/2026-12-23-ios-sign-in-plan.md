# Plan: iOS Sign in with Apple + Auth module (issue #20)

> Executed through craft-code's `dev-workflow`. Criteria and design: [`2026-12-23-ios-sign-in-design.md`](2026-12-23-ios-sign-in-design.md). Branch `feat/ios-sign-in-with-apple`. No production code without a failing test that demanded it; acceptance written up front (increment 3) and kept red until increment 7.

0. [independent] **Docs sync**: record the intake decisions in the durable docs
     - `auth-design.md`: replace client step 5 (no silent refresh; an expired token means the Apple sheet + `/auth/sign-in` again; gate launch/foreground and changes, never yank an open list; 403 on re-verify = sign-out); document `/auth/test-sign-in`.
     - `ios-app-design.md`: `Auth/` layout + session states.
     - `acceptance-testing-design.md`: local backend until `dev` exists; the test-auth path still applies the allowlist; `ttlSeconds`.
     - `implementation-guidance.md` + `.craft-code.yml`: acceptance starts the local API.
     - `docs/implementation/README.md`: index the new notes.
     criteria: docs agree with the design note   files: docs/implementation/*.md (not the new notes), .craft-code.yml

1. [independent] **Backend `/auth/test-sign-in`**
     criteria: 12   files: source/backend/** (models test-sign-in-request; core test-sign-in + extracted issue-relay-token; api config, server, test-auth-controller + tests — file naming per development-guidelines.md)

2. [independent] **Session value + Keychain store**: `AuthSession` (isExpired, name merging), `KeychainSessionStore` (save/load/clear against the real Keychain)
     criteria: 6, 7 (storage half)   files: FamilySync/Domain/AuthSession.swift, FamilySync/Auth/KeychainSessionStore.swift, FamilySyncTests/Domain/AuthSessionTests.swift, FamilySyncTests/Auth/KeychainSessionStoreTests.swift

3. [depends: 1] **Acceptance harness + red journeys**:
     - `project.yml`: `UITest` configuration (`UITEST_BUILD`, local networking), and the acceptance/screenshot schemes test with it.
     - `verify.sh acceptance`: start/stop the local API, pass `TEST_RUNNER_FAMILYSYNC_*`, keep the backend log on failure.
     - `AcceptanceTestCase`: a `signIn(as:)` helper; existing journeys sign in first.
     - New `SignInAcceptanceTests`: no session → sign-in screen; approved → list; rejected → generic message, no list; expired at foreground → verify → list; expired + add → re-verify → item added; relaunch with valid session → list.
     Seen failing.
     criteria: 1, 2, 3, 8, 9a/b, 14 (outer)   files: source/frontend/project.yml, scripts/verify.sh, FamilySyncAcceptanceTests/**, FamilySyncScreenshots/**

4. [independent] **AuthAPIClient**: POST sign-in / test-sign-in; 200 → session, 403 → rejected, transport error or other status → unreachable
     criteria: 2, 3, 4 (mapping)   files: FamilySync/Auth/AuthAPIClient.swift, FamilySync/Auth/AuthOutcome.swift, FamilySyncTests/Auth/AuthAPIClientTests.swift, FamilySyncTests/Support/StubURLProtocol.swift

5. [depends: 2,4] **AuthModel**: launch/foreground gate, signIn outcomes, ensureVerified, 403 clears the session, network failure keeps you gated, name merge on save
     criteria: 1, 3, 4, 5, 6, 7, 8, 10, 11   files: FamilySync/Auth/Authenticator.swift, FamilySync/Auth/AuthModel.swift, FamilySyncTests/Auth/AuthModelTests.swift

6. [depends: 5] **Gate user changes**: `AppContext.ensureVerified`; every user mutation in `TodoListModel`/`RecurringTemplatesModel` awaits it before touching the store; `refresh()` is ungated; the views await the now-async calls
     criteria: 9a, 9b, 9c   files: FamilySync/App/AppContext.swift, FamilySync/Features/**, FamilySyncTests/Features/**, FamilySyncTests/App/**, FamilySyncTests/Support/Fixtures.swift

7. [depends: 3,5,6] **Composition + UI**: `AuthConfiguration`, `AppleAuthenticator`, `TestAuthenticator` (`#if UITEST_BUILD`), `AppleIDButton`, `SignInView`, `AuthGateView`, `FamilySyncApp` wiring (scenePhase → checkSession), `FamilySync.entitlements` → acceptance green
     criteria: 1–5, 8, 9, 13, 14, 15   files: FamilySync/App/**, FamilySync/Auth/{Apple,Test}Authenticator.swift, FamilySync/Features/SignIn/**, FamilySync/FamilySyncApp.swift, FamilySync/FamilySync.entitlements, source/frontend/project.yml

Verification extras: Release build + symbol check that no `TestAuthenticator`/`test-sign-in` is present (13); `scripts/verify.sh` full run.
