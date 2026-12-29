# Plan: known-member profile cache (issue #15)

Store and look up only. Merging an incoming profile against the cached one is issue #35. Avatar generation is #16, the logout wipe is #21, and the UI that reads the cache is #14 and later issues.

## Acceptance criteria (agreed)

1. Given no cached member "abc", when a member "abc" (displayName "Mom", avatar bytes, updatedAt, isSelf false, isCustomAvatar false) is saved, then looking up "abc" returns it with every field intact.
2. Given a cached member "abc", when a member "abc" with different fields is saved, then the lookup returns the new values, exactly one "abc" exists, and no timestamp comparison happens.
3. Given a member saved with no avatar, when it's looked up, then the avatar is absent, not empty.
4. Given no cached member "xyz", when "xyz" is looked up, then the result is "not found" and no error is thrown.
5. Given members "abc" and "def" are cached, when known members are listed, then both are returned. An empty cache returns an empty list.
6. Given a member saved to an on-disk store, when the store is reopened at the same location, then the member is still there.
7. Given an on-disk store written before this change (todos and templates only), when it's opened with the new member table, then its todos and templates still load and the member list is empty.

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

Both increments edit the same files, so they run one after the other.
