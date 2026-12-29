# Pulumi Deploy Workflow — Pipeline Design (issues #11 + #12)

> **Related feature(s):** none directly — this is CI/CD pipeline glue
> supporting infrastructure-design.md and auth-design.md, not a
> user-facing behavior. See `.craft-ops.yml` for this repo's ops
> conventions this note assumes.

This note designs the shape of the new deploy workflow before writing its
YAML (that step is `pipeline-authoring`). It resolves issue #11 (state
bootstrap) and issue #12 (preview/up) as one workflow, per
infrastructure-design.md's "CI integration" section and
implementation-guidance.md's build-order item 4.

**Trigger: manual only.** The workflow's sole trigger is
`workflow_dispatch` (with `stack`/`action` inputs) — there is no `push`
or other automatic trigger. Every run, including bootstrap and
`pulumi preview`, is kicked off on demand by a human; nothing in this
workflow runs as a side effect of a commit landing on `main`.

## Scope decision: image build/push deferred to issue #10

infrastructure-design.md's "Infra deploy" bullet describes one workflow
that both builds+pushes the backend image to `ghcr.io` *and* runs
`pulumi preview`/`up`. This note splits that: **this workflow covers only
the state bootstrap (#11) and `pulumi preview`/`up` (#12)**. Image
build/push is deferred to whichever PR implements issue #10 (the Pulumi
program itself), because:
- There is no Container App resource yet to deploy the image into — an
  image build with nothing consuming its tag is dead work.
- The two are naturally coupled anyway (the Container App resource needs
  the image tag threaded into Pulumi config), so building that logic
  correctly is easier once the Pulumi program exists to receive it.
- Issue #11/#12 are explicitly scoped to state-bootstrap + preview/up by
  the task that created them; adding image build now would be scope creep
  on top of an already-coupled pair.

This is a deliberate, stated deviation from the design doc's bullet, not
an oversight — call it out in the PR description.

## Pulumi program path: an assumption, not yet a fact

Issue #10 (the TypeScript Pulumi program) is still open — no `Pulumi.yaml`
exists anywhere in the repo yet. This workflow is authored against the
assumed future path **`source/backend/infra/`** (TypeScript, alongside
the rest of the backend's single Bun toolchain, per
infrastructure-design.md's "Pulumi program shape": "matching the auth
API's own language... so the backend+infra side is one toolchain"). If
issue #10 lands at a different path, this workflow's `PULUMI_PROGRAM_DIR`
will need a one-line update — called out explicitly in the PR description
as a soft dependency.

**Update:** issue #10 landed as *two* programs, not one —
`source/backend/infra/storage/` and `source/backend/infra/compute/` (see
infrastructure-design.md's "Pulumi program shape") — so this workflow's
single `PULUMI_PROGRAM_DIR` became two, with `storage`'s preview/up
sequenced ahead of `compute`'s.

## Node.js runtime for the Pulumi CLI

Pulumi's `nodejs` language host (the standard runtime for a TypeScript
Pulumi program, matching infrastructure-design.md's "Pulumi program
shape") shells out to a `node` binary to execute the program — it does
**not** run under `bun`, even though `.craft-code.yml` sets
`package_manager: bun` for the rest of the backend/Pulumi TypeScript
side. `bun` stays correct for installing dependencies and running
package scripts (`bun install`, lint/build/test); the actual `pulumi
preview`/`pulumi up` invocation separately needs a real Node.js runtime
on `PATH`, provisioned in this workflow via `actions/setup-node` reading
a repo-root `.nvmrc` (`node-version-file: .nvmrc`), so the version used
in CI stays pinned and in sync with whatever a local contributor's `nvm
use` picks up. `.nvmrc` is pinned to **`26.15.1`**, the current Active LTS
release ("Lithium") as of this PR — confirmed directly against
`nodejs.org/en/download/releases` rather than assumed, since LTS lines
rotate and the one "current" at any earlier writing time is not
reliable to assume by name.

This is stated as an **assumption**, not a confirmed fact: issue #10 (the
Pulumi program itself) doesn't exist yet, so there is no `Pulumi.yaml` to
check for `runtime: "nodejs"` — this note assumes that's what it will
declare, since it's the standard/only well-supported choice for a
TypeScript Pulumi program and matches the design doc's own language
choice. If issue #10's eventual program instead declares something else
(unlikely), this workflow's Node setup step is unaffected either way —
`setup-node` + `.nvmrc` makes `node` available on `PATH` regardless of
how Pulumi's language host happens to invoke it.

## 1. Artifact strategy

Not a conventional build-and-promote-by-digest pipeline — there is no
compiled artifact here (that's `backend-ci.yml`'s job, and later issue
#10/the deferred image-build). The "artifact" an IaC pipeline moves
between environments is the **Pulumi program source at a pinned commit
SHA**, converged declaratively per stack rather than built once and
pointer-promoted. Each stack (`dev`, `prod`) runs its own
`pulumi preview`/`up` against the same checked-out commit with only stack
config differing (Pulumi's per-stack `Pulumi.<stack>.yaml`) — this is the
IaC-pipeline equivalent of "same artifact, different config per
environment" from `promotion.md`, just without a packaged binary in the
middle.

## 2. Stage ordering

Cheapest/most-likely-to-fail first, adapted to what this pipeline
actually checks:

1. **Bootstrap state backend** (idempotent Azure CLI, issue #11) — cheap,
   has to succeed before anything else can even `pulumi login`. Runs
   unconditionally on every trigger, independent of whether the Pulumi
   program exists yet.
2. **Program-exists guard** — near-free `test -f` check. Fails loud
   (explicit annotation + step summary), never silently, if
   `source/backend/infra/Pulumi.yaml` is absent — matching this repo's
   established `scripts/verify.sh` "graceful degradation, never a silent
   skip" convention (implementation-guidance.md). When absent, the job
   reports success (bootstrap-only run) rather than failing the whole
   workflow — there's deliberately nothing beyond the guard to fail yet.
3. **`pulumi preview`** — read-only, diffs against real state; the
   cheapest check that needs the real state backend.
4. **`pulumi up`** — the only stage that mutates real resources; gated
   (see gate map below), and only reachable after a successful preview in
   the same run.

## 3. Gate map

| Stage | Kind | Gate |
|---|---|---|
| Bootstrap | Automated | None — idempotent, safe to re-run unconditionally |
| Program-exists guard | Automated | Fails loud, not hard — explicit skip of remaining stages until issue #10 lands |
| `pulumi preview` | Automated | Runs automatically once bootstrap + guard pass (non-mutating, safe to automate per `promotion.md`'s "automated gates decide by objective criteria") |
| `pulumi up` (dev) | Manual trigger, no approval gate | Only reachable via an explicit human `workflow_dispatch` with `action: up` — the whole workflow is manual-only, there is no automatic trigger of any kind — but no required-reviewer approval beyond that dispatch, since `dev` is the admin's own low-stakes testing stack |
| `pulumi up` (prod) | Human gate | Requires a GitHub Environment (`pulumi-prod`) with required reviewers, configured once in repo Settings → Environments (cannot be expressed in workflow YAML itself — documented as a one-time manual repo-config prerequisite, distinct from the now-automated state bootstrap) |

This follows `promotion.md`'s automated-vs-human split: preview is
non-mutating and objectively safe to automate; `up` against the real
family's resources is exactly the kind of "is now a safe time to change
what's live" judgment call that's reserved for a human.

## 4. Promotion flow

`dev` is always promoted before `prod` is even reachable, structurally:
`workflow_dispatch`'s `stack` input defaults to `dev`, and a `prod` run
additionally sits behind the `pulumi-prod` environment's required
reviewer. There's no automatic dev→prod promotion step — each stack's
`up` is independently triggered, consistent with infrastructure-design.md
's "Environments" section ("no shared mutable infrastructure between the
two"). A human decides when prod gets the same commit dev was just
proven against.

## 5. Reproducibility seams

- `ubuntu-latest`, no macOS dependency (matches `backend-ci.yml`).
- Pulumi CLI and Azure CLI versions pinned via action inputs
  (`pulumi/actions`'s `pulumi-version`, GitHub-hosted runner's preinstalled
  `az` pinned by runner image version — acceptable since `az` itself isn't
  mutating anything semantically version-sensitive here, just resource
  CRUD).
- **Node.js pinned via `.nvmrc` + `actions/setup-node`** (see "Node.js
  runtime for the Pulumi CLI" above) — this is the runtime Pulumi's
  `nodejs` language host actually executes the program under, separate
  from `bun`'s role installing dependencies.
- `bun install --frozen-lockfile` before any Pulumi TypeScript program
  invocation, same discipline as `backend-ci.yml`.
- No network-dependent build step beyond what Pulumi/Azure CLI themselves
  require (there is no separate "build" stage — IaC has no compiled
  artifact to produce reproducibly beyond the `bun install`).

## 6. Secrets and config boundary

Zero long-lived Azure secrets stored in GitHub, per infrastructure-design.md
's explicit OIDC requirement:
- `azure/login@v2` with federated workload identity: `client-id`,
  `tenant-id`, `subscription-id`. These GUIDs identify the app
  registration/tenant/subscription rather than being credentials
  themselves, but they're still stored as GitHub Environment **secrets**
  (`secrets.AZURE_CLIENT_ID` etc.), not Variables — GitHub Variables are
  plaintext-visible in the repo/environment Settings UI at any time and
  are never masked in workflow run logs, whereas Secrets are write-only
  once set (unreadable again via the UI) and are automatically masked
  wherever they'd otherwise appear in logs. The human's explicit
  requirement is that these three values never be visible in CI logs or
  the GitHub UI, which only Secrets satisfy. Secrets are scoped
  per-environment exactly the same way Variables are, so `dev` and `prod`
  can still use different app registrations if desired — switching from
  Variables to Secrets changes nothing about the per-environment OIDC
  scoping below. This is a one-time manual prerequisite (Azure AD app
  registration + federated credential trusting
  `repo:<org>/<repo>:environment:<env>`, configured in Azure, plus the
  matching GitHub Environment secrets) that this PR cannot perform
  without live Azure access — documented, not implemented, in the PR
  description.
- The job's `environment:` key is set to the stack name (`dev`/`prod`),
  which GitHub includes in the OIDC token's `sub` claim
  (`repo:...:environment:dev`) — this is what lets the Azure federated
  credential be scoped per-environment rather than trusting the whole
  repo/branch indiscriminately.
- Pulumi secrets (if the eventual program has any, e.g. Key Vault-adjacent
  config) stay out of this workflow's scope entirely — they're Pulumi
  config/secrets, not GitHub Actions secrets, and that's issue #10's
  concern.
- `permissions: contents: read` at the workflow level (narrowest default,
  same as the two existing workflows), with `id-token: write` added only
  where OIDC federation needs it (the bootstrap and pulumi jobs).

## 7. Evidence of done

- Bootstrap job's own `az` output (resource group/storage
  account/container create calls each report whether they created or
  already-existed) is the evidence idempotency holds — printed plainly,
  not swallowed.
- `pulumi preview`'s diff output is the evidence a prospective change is
  understood before anything mutates; written to the job summary
  (`$GITHUB_STEP_SUMMARY`) so it's visible without digging into raw logs.
- `pulumi up`'s own exit code plus its "resources: N created/updated/
  unchanged" summary is the evidence a stack converged — not just "the
  job turned green."
- None of this is runnable against real Azure resources in this
  environment (no live OIDC credentials here) — see the PR description
  for exactly what was and wasn't exercised locally.

## 8. Failure diagnostics

- `pulumi preview`/`up` output captured to `$GITHUB_STEP_SUMMARY` on every
  run (success or failure) — a failed `up` explains itself without a
  re-run.
- Bootstrap script failures surface the exact failing `az` command (set
  -x-style tracing kept on for this script specifically, since it only
  ever runs in CI, not a human's noisy local shell).
- No ephemeral environment to tear down before logs vanish (unlike a
  docker-compose integration test) — Azure resource state persists by
  design, so there's nothing time-sensitive to collect before teardown.

---
Not implicated beyond the above: this pipeline has no acceptance/
integration test stage of its own (the Pulumi program itself has none
yet per implementation-guidance.md: "The Pulumi program... has no
`verify.sh` stage yet — it has no tests of its own to run this way").
