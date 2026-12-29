# Plan: known-member profile cache (issue #15)

Store and look up, plus moving the name Apple shares on first sign-in from the Keychain into your own cache entry. Merging an incoming profile against the cached one is issue #35. Avatar generation is #16, the logout wipe is #21, and the UI that reads the cache is #14 and later issues.

## Acceptance criteria (agreed)

1. Given no cached member "abc", when a member "abc" (displayName "Mom", avatar bytes, updatedAt, isSelf false, isCustomAvatar false) is saved, then looking up "abc" returns it with every field intact.
2. Given a cached member "abc", when a member "abc" with different fields is saved, then the lookup returns the new values, exactly one "abc" exists, and no timestamp comparison happens.
3. Given a member saved with no avatar, when it's looked up, then the avatar is absent, not empty.
4. Given no cached member "xyz", when "xyz" is looked up, then the result is "not found" and no error is thrown.
5. Given members "abc" and "def" are cached, when known members are listed, then both are returned. An empty cache returns an empty list.
6. Given a member saved to an on-disk store, when the store is reopened at the same location, then the member is still there.
7. Given an on-disk store written before this change (todos and templates only), when it's opened with the new member table, then its todos and templates still load and the member list is empty.
8. Given a sign-in succeeds with a session that has a name and no cache entry exists for that sub, then the cache holds your own entry: that sub and name, no avatar, isSelf true, isCustomAvatar false, updatedAt = sign-in time.
9. Given a cache entry for that sub already exists, when a sign-in succeeds, then the entry is unchanged apart from `isSelf` (criterion 14).
10. Given a stored session (valid or expired) with a name from before this change and an empty cache, when the app checks the session at launch, then your own entry is created.
11. Given the session has no name, when a sign-in succeeds or the app launches, then no entry is created.
12. Given the cache write fails, when a sign-in succeeds, then you're still signed in and the name is still in the Keychain.
13. Given cached entries where another sub is marked self, when a sign-in succeeds or a stored session is checked at launch (with or without a name), then only the session's sub is marked self.
14. Given the session's sub has an entry marked not-self (e.g. from a peer), when a sign-in succeeds, then it becomes self and its name, avatar, updatedAt and isCustomAvatar are unchanged. `isSelf` is never synced, so marking doesn't touch `updatedAt`.

The Keychain keeps its copy of the name. The logout wipe (#21) and the reinstall wipe (#37) decide what happens to it, and keeping it means a failed cache write is retried at the next launch.

## Shape

- A plain value type for a known member in the domain layer.
- A separate store protocol for members, so existing todo-store test doubles don't change.
- The existing SwiftData store conforms to it and keeps member records in the same container, so the logout wipe (#21) drops the cache together with everything else.
- Saving replaces the record for that `sub`. There is no timestamp comparison (that's #35).

## Increments

1. **Save, replace, and look up one member by sub.** Criteria 1, 2, 3, 4.
   Files: `Domain/KnownMember.swift`, `Domain/KnownMemberStore.swift`, `Persistence/Records.swift`, `Persistence/SwiftDataTodoStore.swift`, `FamilySyncTests/Persistence/KnownMemberStoreTests.swift`
2. **[depends: 1] List members; persists on disk; opens a pre-existing store.** Criteria 5, 6, 7.
   Files: the same as increment 1.

3. **[depends: 1] Seed your own entry from the session's name.** Criteria 8–12.
   Files: `Auth/AuthModel.swift`, `FamilySyncApp.swift`, `FamilySyncTests/Auth/AuthModelTests.swift`, `FamilySyncTests/Support/Fixtures.swift`, plus the three name-capture passages in `auth-design.md` and `2026-12-23-ios-sign-in-design.md`.

4. **[depends: 3] Keep exactly one self entry, the signed-in sub.** Criteria 13, 14.
   Files: `Domain/KnownMemberStore.swift`, `Persistence/SwiftDataTodoStore.swift`, `Auth/AuthModel.swift`, their tests, `FamilySyncTests/Support/Fixtures.swift`, and the `isSelf` row in `ios-app-design.md`.

Increments 1 and 2 edit the same files, so they run one after the other.

## Known gaps, with owners

- **App wiring.** No unit test proves that the app hands its on-disk store to the sign-in flow, and no UI reads the cache yet. The first UI that shows your own name (#14) must include an end-to-end check that your name appears after sign-in and at launch.
- **Two self entries for a moment.** Creating your own entry and marking self are two saves. If the mark fails after the create succeeds, two entries are marked self until the next session check repairs it. Nothing reads `isSelf` yet; the first reader (#14) can close this by doing both in one save.
- **Rewrites on every session check.** Marking self fetches and saves every member on each session check, even when nothing changes. That's negligible at family size, but once a view observes the cache (#14), it should only write flags that change, so the view doesn't refresh needlessly.
