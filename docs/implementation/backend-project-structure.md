# Backend Project Structure — apps/packages, Controllers, and Repo Layout

> **Related feature(s):** none directly — this governs how the backend's
> *code* is organized, not a user-facing behavior itself. See
> `development-guidelines.md` for the code-shape/complexity rules this
> complements, and `container-image-security.md` for how the resulting
> `apps/api` gets built into an image.

## Repo-wide top-level layout
This repo's top level splits into exactly two things:
```
docs/      -- everything in docs/features/ and docs/implementation/ (unchanged)
source/    -- all real, buildable code
```
`source/` is the new home for every codebase this repo contains. The
backend is the first thing to live there (`source/backend/`); the iOS app
(currently designed but not yet merged into this repo — see
`implementation-guidance.md`) is expected to land as `source/ios/` or
similar whenever that work is brought into this repo, following the same
split. `ARCHITECTURE.md`, `CONTRIBUTING.md`, and `.craft-code.yml` stay at
the repo root — they're project-level, not code.

## `source/backend/` — a small monorepo, not one flat package
The backend is a Bun workspace with two kinds of members:
```
source/backend/
  apps/
    api/              -- the HTTP app (Elysia), "controllers," Dockerfile, CI entry point
  packages/
    core/             -- use cases, domain logic, ports, and their adapters
    models/           -- Zod schemas for the data this backend exposes externally
```
`apps/*` are deployable/runnable things with an entry point; `packages/*`
are libraries `apps/*` depend on but which have no entry point of their
own. This shape exists specifically so a **second app** can be added later
— a queue-triggered function, a scheduled job, anything that isn't an HTTP
server — that reuses the exact same `packages/core`/`packages/models`
without duplicating a single line of business logic. Nothing about
`packages/core` or `packages/models` may assume HTTP is the trigger.

### `packages/core` — use cases, domain logic, ports, and adapters
Everything that's true regardless of what triggers it:
- **Domain logic** — pure functions over plain data (what was already in
  this repo's `domain/` directory: email normalization, allowlist
  membership, Apple identity-token verification, relay-token claim
  construction/signing). No framework, no I/O.
- **Use cases** — the orchestration of domain logic + ports into one
  complete operation (e.g. "sign someone in": verify their identity token,
  check the allowlist, issue a relay token). A use case's inputs and
  outputs are plain data, never `Request`/`Response` — that boundary is
  `apps/api`'s job, not core's. This is what makes a use case callable
  from an HTTP controller today and from a completely different trigger
  (a queue message, a cron job) later with zero change.
- **Ports** — the interfaces a use case depends on (`AllowlistSource`,
  `AppleJwksClient`, `SigningKeyProvider`), unchanged from this repo's
  existing `ports/` directory.
- **Adapters** — real implementations of those ports. Adapters that are
  generically reusable regardless of trigger (e.g. fetching Apple's JWKS
  over HTTP, reading a static in-memory allowlist/signing key) belong here
  too, since there's nothing HTTP-request-specific about them — they're
  infrastructure the use case needs, not HTTP wiring. An adapter that
  *is* genuinely specific to one app (there are none of those yet) would
  live in that app instead.

### `packages/models` — Zod schemas for externally-exposed data only
Zod schemas for the shapes this backend actually puts on the wire to a
caller: today, the sign-in request body shape and the relay-token response
shape. This is deliberately **not** the place for internal-only config
(e.g. the app's `AppSettings`/env schema) — that's never exposed to a
caller, so it stays in `apps/api` next to the code that reads it. The line:
if a shape crosses the boundary to/from an external caller, it's a model;
if it's purely internal wiring, it isn't.

### `apps/api` — HTTP in, use case, HTTP out — nothing else
This is the thin transform layer: turn an HTTP request into a use case's
input, call the use case, turn the use case's output into an HTTP
response. No business logic lives here — if a decision requires knowing
*why*, it belongs in `packages/core`, not here. Concretely, this app also
owns everything that's genuinely HTTP/runtime-specific: the Elysia server
and its lifecycle (`Server`, per the existing design), the config/settings
loader (`AppSettings`, Zod-validated from env — internal, not a `models`
shape), the route "controllers" (see below), the Dockerfile, and this
app's own CI workflow.

## Routes as "controllers" — a pattern, not necessarily a class
Every route (or cohesive route-group) gets its own small module whose job
is exactly the HTTP-in/use-case/HTTP-out transform above — call it a
"controller" by role, not by requiring a `class`. A controller:
1. Parses/validates the incoming request against a `packages/models`
   schema.
2. Calls the relevant `packages/core` use case with plain data.
3. Maps the use case's result onto an HTTP response (success and
   failure cases alike), validating the outgoing shape against a
   `packages/models` schema where one exists.

Route groups stay composable Elysia plugins (unchanged from the existing
design) — a controller module exports the plugin-building function; the
app composes controllers together the same way it already composes route
groups.

## Route naming
Auth routes are grouped under `/auth`, kebab-case path segments:
**`POST /auth/sign-in`** (superseding the earlier `/auth/signin`) is the
first route in that group; the grouping is exactly what gives a second
future auth route (or a second route group entirely) a clear, obvious home
without restructuring anything.

## Why this now, not later
This repo's own "least code that meets the criteria" bias
(`development-guidelines.md`) would normally argue against building
multi-package structure for a single HTTP endpoint. The justification
here is explicit and forward-looking, not speculative: the next real
addition to this backend is expected to be a non-HTTP-triggered piece
(stated directly, not inferred), and this structure is what lets that
land as a new `apps/*` member reusing `packages/core`/`packages/models`
wholesale — the alternative is a painful split-apart later, once business
logic has already grown entangled with HTTP-specific code.
