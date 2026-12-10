# Container Image Security

> **Related feature(s):** none directly — this governs how any container
> image in this repo (currently: the Bun-based auth API, see
> `backend-relay-design.md` and `infrastructure-design.md`'s "Container
> image and registry") gets built, not a user-facing behavior itself.
> See `development-guidelines.md` for the code-level rules this
> complements at the image-build level.

These rules apply to every Dockerfile this repo ever has, not just the
auth API's. The reasoning is the same thread running through this
project's other security choices (the allowlist's zero-data rejection,
the relay's no-persistence guarantee): assume a component *can* be
compromised, and design so that when it is, the blast radius is as small
as possible — not "this probably won't happen."

## Non-negotiable rules

### Always define and switch to a custom, non-root user
**Never** run a container as root (the implicit default in most base
images). Every Dockerfile explicitly creates a least-privilege user and
group, `chown`s the app's files to it, and `USER`s to it before the
container's entrypoint runs:
```dockerfile
RUN addgroup --system app && adduser --system --ingroup app app
COPY --chown=app:app . /app
USER app
```
**Why:** if the running process is ever compromised (a dependency RCE, a
deserialization bug, anything), running as root inside the container is
one fewer barrier between "the app process is compromised" and "the
attacker has root in this container's namespace" — which is itself one
step closer to a host/container-breakout if any other misconfiguration
(an unnecessary capability, a mounted host path) is also present. A
non-root user doesn't prevent compromise, but it meaningfully caps what a
compromised process can do next (can't bind low ports, can't write to
most of the filesystem, can't install packages).

### Never mount the Docker socket into a container
`/var/run/docker.sock` is never mounted into any container this repo
builds or runs, under any circumstance — there is no feature in this
design (auth API, relay) that needs one container to control other
containers or the host's Docker daemon.

**Why:** the Docker socket is root-equivalent control over the *host* —
anything with access to it can spawn a new, privileged container that
mounts the host filesystem, trivially escaping any container boundary
entirely. It is one of the most well-known container-escape vectors that
exists, specifically because it looks like "just a file" rather than what
it actually is: a direct line to host root. If a future feature seems to
need it, that's a sign the feature needs a different design, not an
exception to this rule.

### No privileged mode, no added capabilities
Never run with `--privileged`. Drop all Linux capabilities and add back
only what's strictly required (for this repo's plain HTTP server on
Container Apps: none). **Why:** `--privileged` and extra capabilities
(`NET_ADMIN`, `SYS_ADMIN`, etc.) exist to let a container act like part of
the host kernel — exactly the opposite of the containment this whole list
is trying to preserve. Default-deny; add a specific capability back only
with a stated reason, same spirit as this project's "no interface with
one implementation" / least-structure bias elsewhere
(`development-guidelines.md`).

## Build hygiene rules

### Multi-stage builds — ship only the runtime artifact
Build with dev dependencies/compilers in one stage, copy only the
finished runtime artifact into a clean final stage based on a minimal
image (e.g. `oven/bun:slim` rather than the full image):
```dockerfile
FROM oven/bun:1 AS build
WORKDIR /app
COPY . .
RUN bun install --frozen-lockfile && bun build ./src/index.ts --outdir dist

FROM oven/bun:1-slim AS runtime
WORKDIR /app
COPY --from=build /app/dist ./dist
RUN addgroup --system app && adduser --system --ingroup app app
USER app
ENTRYPOINT ["bun", "run", "dist/index.js"]
```
**Why:** the final image ships none of the build tools, dev dependencies,
or source structure an attacker could otherwise use to understand the app
or find a foothold — smaller attack surface and smaller image, for free.

### Never bake secrets into the image
No API keys, tokens, or `.env` files `COPY`'d in; no secret passed as a
build `ARG` that ends up persisted in a layer. **Why:** image layers are
immutable and often cached/pushed to a registry — a secret written in an
early layer is still recoverable from that layer even if a later layer
deletes the file. Secrets (the relay token signing key, any Key Vault
access) are injected at **runtime** via Container Apps' secret/env
binding sourced from Key Vault (`auth-design.md`), never baked in at
build time.

### Pin the base image, don't float on `:latest`
Reference a specific version (ideally a digest, e.g.
`oven/bun:1-slim@sha256:...`), not `oven/bun:latest`. **Why:** two
reasons, both real: reproducibility (the same Dockerfile should produce
the same image later), and supply-chain integrity (a floating tag can be
silently repointed upstream to a different, possibly compromised image; a
digest can't be).

### `.dockerignore` the build context
Exclude `.git`, `.env*`, local config, and anything not needed at runtime
from the build context. **Why:** anything in the build context can end up
in a layer by accident (a stray `COPY . .` before the `.dockerignore` is
tightened); excluding it is cheap insurance against leaking repo history
or local secrets into a pushed image.

### No shell-level debug tooling in the runtime image
No SSH server, no package manager left installed, no shell beyond what
the runtime strictly needs, in the final stage. **Why:** the same
reasoning as multi-stage builds — every tool present is something a
compromised process can use next; debugging happens via logs
(`backend-relay-design.md`'s logging guidance) and local reproduction, not
by shelling into a running production container.

### Prefer a read-only root filesystem at runtime
Where the platform supports it (confirm Azure Container Apps' current
support at implementation time), run with a read-only root filesystem,
with an explicit writable `tmpfs` mount only if something genuinely needs
to write at runtime (this app's stateless auth API shouldn't). **Why:**
combined with the non-root user above, this caps a compromised process's
ability to persist anything — no dropped webshell, no modified binary
that survives a restart.

### Scan images for known vulnerabilities in CI
Add an image scan (e.g. Trivy, or `docker scout`) as a required Lane 2 CI
gate (`CONTRIBUTING.md`) on every image build, the same way lint and tests
already gate a PR (`development-guidelines.md`). **Why:** a base image or
a dependency can carry a known CVE the day it's built, independent of
anything this repo's own code does — catching it before deploy is strictly
better than finding out after.

## Applying this to the auth API specifically
`infrastructure-design.md`'s Container image and registry section is
where this gets built for real: a Bun-based multi-stage Dockerfile per
the rules above, scanned and pushed to `ghcr.io` by the infra-deploy
workflow, with the Container App's managed identity (not a baked-in
secret) used to reach Key Vault at runtime. If/when this repo gains a
second container (e.g. if the relay ever moves off Web PubSub — see
`backend-relay-design.md`'s "why this shape" for why that's not currently
planned), every rule here applies to it too, with no exceptions carved
out by default.
