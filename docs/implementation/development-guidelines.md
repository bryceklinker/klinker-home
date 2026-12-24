# Development Guidelines — Linting, Complexity, Separation of Concerns

> **Related feature(s):** none directly — this doc governs how every
> feature's implementation is written, not a user-facing behavior itself.
> See [`CONTRIBUTING.md`](../../CONTRIBUTING.md) for *when* a change needs
> a PR; this doc is about what "good" looks like once you're writing the
> code itself, for any Lane 2 change in any language in this repo (Swift,
> the backend's language, Pulumi's language, CI scripts). For how a
> *Docker image* specifically should be built and run, see
> [`container-image-security.md`](container-image-security.md) -- a related
> but distinct set of rules (image/runtime hardening, not code shape).

These rules exist for one concrete reason that keeps coming up elsewhere
in this repo's own docs: `implementation-guidance.md`'s testing strategy
depends on the hardest logic (the sync merge rule, recurrence rollover, the
auth allow/deny decision) being pure, small, and isolated enough to unit
test without a device, simulator, or network. Every rule below is in
service of keeping that true — none of this is style for its own sake.

**Provenance:** this reasoning is drawn directly from the `craft-code`
plugin's `code-style` skill (and its `references/smells.md`), not
independently invented — the "least code that meets the criteria," small
functions, immutability, null-avoidance, and why-only-comments rules below
are that skill's house style, applied to this project's specifics. The
machine-readable counterpart to this doc is the repo's
[`.craft-code.yml`](../../.craft-code.yml), which the `craft-code` plugin's
skills (`code-style`, `strict-tdd`, `dev-workflow`, `verification`, ...)
read directly instead of guessing — `stack`/`git`/`paths` are filled in
already; `commands`/`acceptance_env` are deliberately left commented out
until real build/test/lint commands exist to put there (see that file's
own header comment for why). Keep both in sync: if a rule changes here,
check whether `.craft-code.yml` needs the matching command/path update
too.

## The core principle: the least code that meets the criteria
Fewer files, types, layers, parameters, and options, for the same
guarantees. No interface with one implementation, no wrapper that only
forwards, no option nobody asked for, no defensive check for a state that
can't occur, no helper used once. When in doubt, this wins over adding
structure "for later" — see `docs/implementation-guidance.md`'s own open
questions for where real decisions are still deliberately deferred rather
than speculatively pre-built.

## Linting
Every language surface in this repo gets a linter wired into CI as a Lane
2 gate (per `CONTRIBUTING.md`) — a PR cannot merge with lint failures,
same as it can't merge with a failing test:
- **iOS/Swift**: SwiftLint, with the complexity rules below enabled (not
  just the default style rules).
- **Backend (Bun/TypeScript) and Pulumi (also TypeScript, see
  `infrastructure-design.md`)**: ESLint with `typescript-eslint`'s
  complexity-aware rules enabled (`complexity`, `max-lines-per-function`,
  `max-depth`, `max-params`), run via `bun x eslint` — no separate Node
  install needed since Bun provides its own JS/TS runtime and package
  manager.

**Why a linter and not just a style guide:** a human reviewer's attention
is the scarcest resource in Lane 2's review step (`CONTRIBUTING.md`).
Every style nit a linter catches automatically is one less thing the
reviewer has to flag by hand, and one less thing that depends on someone
remembering to look — it's the difference between "this rule exists" and
"this rule is enforced."

## Code complexity rules (and why each one exists)
These are deliberately *not* hand-wavy "write good code" advice — each is
enforceable by the linter, so a violation is a lint failure, not a
reviewer's judgment call:

| Rule | Threshold | Why |
|---|---|---|
| Function length | ~10 lines is the point to stop and look; well past it is a real problem | Length almost always means a function is doing more than one thing, so it can't be named for a single purpose or understood at a glance. |
| Cyclomatic complexity | 10 as the lint warning threshold (a common, reasonable linter default) | Past roughly 10 independent paths through a function, a reviewer (or a test-writer) can no longer enumerate all of them with confidence — untested paths start hiding in plain sight. |
| Nesting depth | 3 levels of nested control flow | Each extra level roughly doubles the mental stack a reader has to hold; nesting this deep is almost always resolvable with guard clauses / early returns instead. |
| Parameter count | ~4 | Beyond that, a function is usually doing several unrelated things, or needs its inputs collected into one named value instead. |
| File / type length | enough to prompt "does this need splitting?" well before it becomes a `Service`/`Manager`/`Utility` grab-bag | A large class is a merge-conflict magnet and a sign single responsibility already broke down — see "Large class" below. |

Concretely, this is what the rules mean day to day:
- **Branches are guard clauses or single-line returns.** An `if`/`switch`
  with multi-line logic *inside* each branch is the "sprawling control
  flow" smell — push each branch's work into a named function so the
  branch itself is one line.
- **Loop bodies are a line or two.** A loop body doing real per-item work
  inline conflates iteration with logic, so neither is independently
  testable — extract the per-item work into its own named, testable
  function.
- **No `Service`/`Manager`/`Utility` catch-alls.** These are the "large
  class" smell in practice — a type with many unrelated reasons to
  change. Decompose into focused operations (a plain input value plus the
  function that handles it) instead of a slightly smaller grab-bag.

## Separation of concerns (and why it's not optional here)
State the principle once, then apply it consistently across every surface
in this repo:

**Domain/business logic must have zero dependency on any framework, I/O,
persistence, or networking type.** It is plain functions over plain data.
Framework-facing code is a thin adapter around it, never where the logic
itself lives.

Concretely, per `ios-app-design.md`'s project layout:
- `Domain/` (the `TodoItem`/`RecurringTemplate` models, the merge rule, the
  recurrence-rollover algorithm) imports nothing from SwiftUI, SwiftData, or
  Network — see `sync-protocol-design.md`'s merge rule and
  `ios-app-design.md`'s rollover logic, both specified as pure functions
  over plain data for exactly this reason.
- `Persistence/` wraps SwiftData *around* `Domain`'s types; it doesn't
  contain business logic of its own.
- `Sync/` wraps the WebSocket connection around `Domain`'s pure merge
  function; the merge decision itself lives in `Domain`, not in the
  networking code.
- `Features/` (SwiftUI views) only ever calls into a view model, never
  reaches into persistence or networking directly.

The same split applies to the backend (`backend-relay-design.md`): token
verification and the allowlist check are pure functions (claims in →
allow/deny out), and the relay's routing decision is a pure function
(envelope + room state in → list of target connections out) — the actual
HTTP/WebSocket handling is a thin adapter calling them, not where the
decision logic lives. It applies to infrastructure too
(`infrastructure-design.md`): resources are grouped into modules by
concern (secrets, relay, auth API) rather than one flat program, so one
concern's resources can be reviewed without wading through all of them.

**Why this is enforced here, not just encouraged:** this is the specific
property that makes `implementation-guidance.md`'s testing strategy
possible at all — "write fast, plentiful unit tests for the merge rule and
recurrence rollover first, no device/simulator/network needed." If that logic
were entangled with SwiftUI, SwiftData, or live HTTP calls, every test of
it would need a simulator or a real network, which is slower, flakier, and
in this orchestration environment (no Xcode — see `implementation-guidance.md`)
sometimes not runnable at all. Separation of concerns isn't an aesthetic
preference in this repo; it's load-bearing for the whole testing strategy
the rest of these docs already assume.

## A few more rules worth stating explicitly
- **Immutability by default.** Construct values fully formed and return
  new ones rather than mutating in place; mutation is the root of most
  aliasing/concurrency bugs and should be isolated to the smallest scope
  that genuinely needs it (relevant here: the relay's connected-peer set
  per room, `backend-relay-design.md`, is one of the few places mutable
  state is actually warranted).
- **Avoid nulls.** Prefer an empty collection or a null-object-style
  default over a nullable return; never use a force-unwrap/non-null
  assertion to silence a real "this could be absent" case — narrow it
  with a guard clause or return a result the caller must handle. Expected
  failure (an unauthenticated connection, an allowlist miss) is a returned
  result with a named reason, not a thrown exception.
- **Comments explain *why*, never *what*.** A comment restating what the
  code does goes stale silently and usually compensates for an unclear
  name — rename/extract instead. Keep comments only for a genuine
  constraint the code can't express on its own (the few already in these
  docs, e.g. *why* the relay never persists content, are exactly that
  kind of comment, just at the design-doc level rather than in code).
  In practice, write a why-comment only where the code would otherwise
  look wrong and be "fixed" into a bug (a delegate the OS holds weakly, a
  deliberately swallowed error); don't cite issues or criteria, restate
  docs, or narrate. One plain sentence is usually enough.
- **Docs record design and decisions; code identifiers belong in code.**
  Markdown docs describe the shape of the system, the decisions and why
  they were made, because the code already holds the specifics and
  keeping both in sync is wasted effort that drifts silently.
  - **Stays:** wire contracts (endpoints, status codes, request and
    response shapes, environment settings) are design; operator-facing
    commands are how people run things (e.g. `scripts/verify.sh <stage>`);
    links between docs and to feature files are fine.
  - **Goes:** source file, folder, class, type, function, view and key
    names (including Keychain and config keys), and paths into source or
    artifact folders. Describe the module, capability or behaviour in
    plain words instead.
- **No duplicated branching over the same `kind`.** The `TodoItem.kind`
  (recurring vs. ad-hoc) or message `type` discriminator
  (`sync-protocol-design.md`) should be switched on in exactly one place
  per concern (e.g. one factory, one router) — if the same switch/if-else
  ladder over it starts appearing in a second place, that's the
  duplicated-switch smell; consolidate it rather than copying it.

## Naming conventions
Three narrow, mechanical naming rules for the backend (Bun/TypeScript)
side, beyond the complexity and separation-of-concerns rules above —
adopted directly as PR feedback rather than designed up front, worth
stating here so later code follows them without re-litigating. None is
linter-enforced today (the "Enforcement" section below is about the
complexity thresholds above, not these) — a reviewer catching a drift
from any of them is the actual check, same as for any other naming
convention in this repo:
- **Zod schema constants are PascalCase** (e.g. `SignInRequestSchema`,
  `RelayEnvelopeSchema`, `AppSettingsSchema`), not camelCase. A Zod schema
  is a reusable type-level construct — it has an inferred `type` sitting
  right next to it (`z.infer<typeof X>`) — so naming it like the type it
  stands in for, not like an ordinary value, keeps the two visually paired
  at every call site and distinguishes it at a glance from the plain
  functions and values around it.
- **TypeScript test files use the `.spec.ts` suffix, not `.test.ts`**, and
  drop any qualifier infix the file under test might suggest — plain
  `<Name>.spec.ts` only, so `auth-controller.spec.ts` and
  `web-pub-sub-controller.spec.ts`, not `auth-controller.http.spec.ts` or
  `web-pub-sub-controller.http.spec.ts`. The qualifier (what kind of test
  it is — HTTP-level, unit-level, whatever) isn't load-bearing for the
  glob or the reader and just adds a word to parse; one suffix, with
  nothing appended to it, is one less thing a reader has to notice varies
  from file to file. `bun test` itself already treats
  `.test.ts`/`.spec.ts` identically, so this is purely a
  human-readability convention, not a runner requirement.
- **TypeScript file names are kebab-case** (e.g. `static-allowlist-source.ts`,
  `relay-envelope.ts`, `web-pub-sub-controller.ts`), not camelCase or
  PascalCase — this is about the file on disk only, not what it exports:
  a file can still export a PascalCase class (`WebPubSubRoomAdapter`) or
  a camelCase function (`handleRelayMessage`) under a kebab-case name
  (`web-pub-sub-room-adapter.ts`, `handle-relay-message.ts`). Directory
  names are unaffected by this rule (`useCases/`, `controllers/`, etc.
  stay as they are) — this is purely about the leaf file name, the one
  thing a case-sensitive filesystem and a quick glance at an import path
  both have to deal with letter-by-letter.

## Enforcement
These thresholds and rules are enforced by the linter as a required Lane 2
CI gate (`CONTRIBUTING.md`), run via the single `scripts/verify.sh lint`
command (see `implementation-guidance.md`'s "Verification" section) rather
than a different linter invocation per stack — until implementation
starts on the macOS machine, this doc is the agreed target configuration
for whoever sets up SwiftLint/ESLint, not yet a running check.
