# Features (Gherkin)

Each `.feature` file here describes **what the app needs to do, from a
family member's point of view** — observable behavior only (what they see
and do), in Given/When/Then scenarios. No implementation detail belongs
here: no data models, message formats, cloud services, or algorithms.

Every file opens with a comment pointing at the implementation doc(s) in
`../implementation/` that realize it. When a feature's behavior changes,
update the scenario here first — it's the statement of intent the
implementation docs exist to satisfy.

| Feature file | Covers |
|---|---|
| `shared-todo-list.feature` | The combined recurring + ad-hoc todo list day to day |
| `recurring-todo-set-management.feature` | Adding/editing/pausing/removing recurring todos, including their recurrence interval (weekly default, bi-weekly/monthly/annually/etc. configurable) |
| `sign-in-and-access-control.feature` | Sign in with Apple, the approved-member list, logout wipe |
| `peer-to-peer-sync.feature` | How a change reaches other family members' phones |
| `member-identification.feature` | Seeing which family member made a change, by name and by picture |
| `todo-assignment.feature` | Assigning a todo to a specific known family member |
