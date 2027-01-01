# Infrastructure Design — Pulumi, Self-Managed State, CI Integration

> **Related feature(s):** none directly — this doc supports how `backend-relay-design.md` and `auth-design.md` get deployed, not a user-facing behavior itself.

The backend (auth API + relay, see backend-relay-design.md) is stood up
entirely as code with **Pulumi** — no manual click-ops provisioning. This
doc is the IaC design; it does not contain the actual Pulumi program (that
is written on whichever machine does implementation, same as the rest of
this repo's docs).

Cloud provider: **Azure** (see backend-relay-design.md's "Decision: Azure"
section for the choice and the Cloudflare alternative that was considered
and not taken).

## Always-free-tier bias
**Every Azure resource/SKU choice in this design defaults to the service's
Always Free tier when one exists**, and accepts that tier's limits as a
deliberate constraint rather than switching services to avoid them — the
same "accept the constraint, it fits family scale" pattern already used
elsewhere in this project (e.g. the relay's no-persistence tradeoff in
sync-protocol-design.md). Concretely, in this design:

| Resource | Always-free option? | What's accepted |
|---|---|---|
| **Azure Container Apps** (auth API) | Yes — a genuine always-free monthly compute/request grant (not a 12-month trial); confirm the exact current vCPU-second/GiB-second/request numbers on Azure's pricing page at implementation time, since these figures do get revised. | Configure the Container App with `minReplicas: 0` (scales to zero when idle) and modest CPU/memory requests, so family-scale traffic comfortably stays inside the free grant. |
| **Azure Web PubSub** (relay) | Yes — the **Free (F1)** SKU is always free, not time-limited (confirm current connection-count/message-count caps at implementation time). | Accept F1's connection and daily-message caps. At a handful of family phones, this is expected to be comfortably within them; if it ever isn't, that's a real signal usage has outgrown "family scale," not a reason to pre-emptively upgrade. |
| **Azure Cosmos DB** (optional — APNs device tokens for push-triggered wake, sync-protocol-design.md) | Yes — Cosmos DB's always-free tier (confirm current RU/storage allowance) comfortably covers a handful of small key-value records. | None of substance at this data volume. |
| **Azure Key Vault** (allowlist secrets manager) | **No** — there is no always-free Key Vault SKU; it's billed per operation at a very low per-10,000-operations rate. | Not a switch-services case — just keep operation volume low (the auth API caches the allowlist in memory for a short TTL per auth-design.md, rather than hitting Key Vault on every request) so the negligible cost stays negligible. |
| **Azure Storage Account** (Pulumi state backend) | **No** — standard pay-as-you-go blob pricing, no always-free SKU. | Same reasoning as Key Vault: the data volume (Pulumi state files) is tiny, so cost is pennies regardless; accept the small real cost rather than contorting the design to avoid it. |
| **Log Analytics workspace / Application Insights** (observability-design.md) | Partial — ingestion has a small included-free daily allowance, but this is primarily a usage-based cost, not a free SKU. | Controlled by **retention**, not by avoiding the service: see observability-design.md's "Cost and retention" for the explicit short-retention settings (30 days Analytics / 8 days Basic Logs) this project sets via the workspace's Pulumi-managed `retentionInDays`, plus an Azure Cost Management budget alert as a technical backstop. |

The two strict "No" rows (Key Vault, Storage Account) are honest
exceptions stated plainly rather than glossed over: this design is
*heavily influenced* toward always-free resources, not restricted to only
them — a resource with no free SKU and a genuinely negligible cost at
this scale is still the right choice over a convoluted workaround that
avoids it. The Log Analytics row is a different shape of exception: a
usage-based cost this design actively controls via retention/budget
rather than tier selection, since there's no "always free" telemetry SKU
to pick.

## The backend-storage decision
Pulumi's own managed service ("Pulumi Cloud") is explicitly **not** used
for state storage — instead, Pulumi's **self-managed backend** feature
points state at a storage location inside Azure itself:
`pulumi login azblob://<container-name>`, backed by an Azure **Storage
Account** + **Blob container** Pulumi manages state in. State lives in the
same Azure subscription as the resources it describes, with no
third-party Pulumi Cloud dependency.

## The bootstrap chicken-and-egg
Pulumi needs a storage location to log in to *before* it can manage
anything else — but that storage account/container is itself
infrastructure. **Decided:** this is not a manual one-off step a human
has to remember to run once per environment — it's an **idempotent step
inside the CI/CD pipeline itself**, specifically the first job of the
deploy workflow below (`.github/workflows/deploy.yml`), separate from
the main Pulumi program:
- `scripts/bootstrap-pulumi-state.sh` runs `az group create`, `az storage
  account create`, `az storage container create` — each a no-op if the
  resource already exists — to guarantee the resource group, storage
  account, and blob container the state backend needs exist, using the
  same OIDC authentication as the rest of the workflow (see "CI
  integration" below).
- Because this runs on every deploy-workflow invocation rather than once
  by hand, it's **self-healing**: a deleted or recreated state storage
  account repairs itself on the next pipeline run instead of failing with
  an opaque Pulumi backend error that only a human who remembers the
  original one-off step would know how to fix.
- After bootstrap confirms the backend exists, the same workflow's
  subsequent jobs run `pulumi login azblob://...` + `pulumi preview`/`up`
  to manage everything else — the Container App, Web PubSub hub config,
  Key Vault, and so on from backend-relay-design.md.
- Optionally, once bootstrapped, the storage account can itself be
  imported into the main Pulumi program's state (`pulumi import`) so it's
  tracked going forward too — not required, but tidy.

## Pulumi stack secrets provider
Creating a *brand-new* stack against the azblob self-managed backend
needs an explicit secrets provider up front — there's no Pulumi Cloud to
broker per-stack secret encryption the way the hosted service does.
**Decided: passphrase-based** (`PULUMI_CONFIG_PASSPHRASE`), the same
"accept the simple, low-friction option" pattern already used elsewhere
in this design (GHCR over ACR, azblob self-managed state over Pulumi
Cloud itself) — Pulumi derives an encryption key from the passphrase;
nothing else to provision.

One passphrase **per environment**, not shared across `dev`/`prod` —
consistent with "Environments"' "no shared mutable infrastructure between
the two." Stored as a GitHub Environment secret named
`PULUMI_CONFIG_PASSPHRASE`, scoped per GitHub Environment (`dev`, `prod`)
exactly like the existing `AZURE_CLIENT_ID`/`AZURE_TENANT_ID`/
`AZURE_SUBSCRIPTION_ID` secrets already are — the same secret *name*, a
different *value* per environment, so a job's own `environment:` key
resolves the right passphrase with no branching logic in the workflow. A
one-time manual prerequisite, same category as those OIDC secrets: a
human generates a high-entropy random string per environment and sets it
(`gh secret set PULUMI_CONFIG_PASSPHRASE --env dev`, then again `--env
prod`) before the first `pulumi up` against that environment. Skipping
this fails with Pulumi's own error — "could not create secrets manager
for new stack: passphrase must be set" — on the first deploy to that
environment, not silently.

**Rejected: a cloud-KMS-backed secrets provider** (`azurekeyvault://`,
backed by the `storage` stack's own Key Vault). It looks tempting since
this design already has a Key Vault sitting right there, but it
reproduces the exact bootstrap chicken-and-egg "The bootstrap
chicken-and-egg" above describes for the state-backend storage account
itself: the Key Vault that would hold the encryption key doesn't exist
until `storage`'s own first successful `pulumi up` — exactly the run
that's failing to get off the ground without a secrets provider already
configured. Worth revisiting once `storage` has deployed successfully at
least once per environment; passphrase is what gets the very first
deploy unblocked.

## Pulumi program shape
**Two Pulumi projects per environment**, not one — split by resource
lifecycle, the same durable-vs-disposable distinction this design already
applies resource-by-resource (see the always-free-tier table above),
promoted to the stack level:

- **`family-sync-infra-storage`** — the durable, data-holding resources:
  Resource Group, Key Vault (standard SKU — no free SKU exists, see
  above) + its secrets, Log Analytics workspace (`retentionInDays` set
  explicitly to the short floor from observability-design.md, never left
  at the provider's own default) + a separate Basic Logs table for
  verbose/debug-level data, and an Azure Cost Management budget alert on
  the resource group.
- **`family-sync-infra-compute`** — the runtime resources: Azure Web
  PubSub service (**Free (F1) SKU** + hub configuration + a
  diagnostic-settings resource scoped to `ConnectivityLogs` and metrics
  only, never a content-capturing category — see observability-design.md's
  "Explicit, named boundary on what 'enabling diagnostics' means here") —
  stateless by design (sync-protocol-design.md's no-persistence
  guarantee), so it sits with compute, not storage; the Container Apps
  Environment and both Container Apps (auth API and relay, see
  backend-relay-design.md), each `minReplicas: 0` with a managed
  identity; and the Key Vault RBAC role assignments granting those
  identities read access to the specific secrets they need — the
  assignments live in `compute` because they're driven by compute's own
  identities, even though the vault they grant access to lives in
  `storage`.

Both projects are TypeScript (matching the auth API's own language,
decided by its Bun runtime, backend-relay-design.md), and **dev**/**prod**
each get their own full pair of stacks — four stacks total, no resource or
state shared across environments, consistent with "Environments" below.

(Optional, still not built: a Cosmos DB account, always-free tier, if
push-wake device tokens are implemented — storage, by the same reasoning
as Key Vault.)

(The bootstrap Storage Account/container, optionally imported per above,
is its own concern — not managed by either `storage` or `compute`.)

### Crossing the storage/compute boundary: by name, never by state
`compute` never reads `storage`'s Pulumi state — no `pulumi.StackReference`,
no cross-stack outputs. The two projects are coupled only through a
**shared naming authority**: one small, pure, directly-unit-tested module
(`ResourceNamer`) that both programs import and call independently with
the same `(environment, layer, resourceKind)` inputs, deterministically
producing the identical Azure resource name on both sides with zero
runtime coupling between the two stacks.

Where `compute` needs more than the bare name — the Key Vault's URI to
build a Container App secret's `keyVaultUrl`, the Log Analytics
workspace's `customerId`/shared key for the Container Apps Environment's
log configuration, or either resource's ARM id for an RBAC scope or a
diagnostic-settings `workspaceId` — it resolves that by calling Azure's
own read-only "get an existing resource by name" data sources
(`azure-native.keyvault.getVault`,
`azure-native.operationalinsights.getWorkspace`/`getWorkspaceSharedKeys`),
passing the same `ResourceNamer`-computed name. This is a live read
against Azure itself, gated by the compute identity's own Azure RBAC —
not a read of `storage`'s Pulumi state, and not something that can drift
out of sync with it.

**Why this instead of `StackReference`:** `compute`'s preview/up never
needs `storage`'s Pulumi backend to be reachable, only for the real Azure
resources to already exist — a materially different (and smaller) failure
surface than a cross-stack output reference, which can fail on a missing
stack, an unpublished output, or an output whose shape changed upstream.
If `compute` is ever deployed against an environment where `storage`
hasn't been deployed yet, the failure is a plain "resource not found"
from the Azure data-source call — clear enough on its own that CI doesn't
need to pre-flight-check for it, though the deploy workflow still
sequences `storage`'s `up` ahead of `compute`'s for the ordinary case
where both change together in one dispatch.

### Resource naming
Every resource name is generated by one shared, directly-unit-tested
naming module (`ResourceNamer`) rather than built ad hoc per file, and
follows the Cloud Adoption Framework's [recommended Azure resource
abbreviations](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-abbreviations):
`rg` (resource group), `kv` (key vault), `log` (Log Analytics workspace),
`wps` (Web PubSub), `cae` (Container Apps environment), `ca` (Container
App) — composed as `<abbreviation>-familysync-<env>` (container apps add
a workload qualifier: `ca-familysync-api-<env>` /
`ca-familysync-relay-<env>`). The Cost Management budget alert has no CAF
entry; `budget` extends the convention consistently. This is also *how*
`storage` and `compute` agree on a resource's name without sharing
Pulumi state — see "Crossing the storage/compute boundary" below.

### State management
Both `storage` and `compute` log in to the **same** per-environment
self-managed Azure Storage Account (`stfspulumidev`/`stfspulumiprod`,
"The backend-storage decision" above) — one Pulumi backend can and does
hold state for multiple projects side by side, distinguished by project
name. This is an existing-mechanism side effect, not a new resource: the
bootstrap script already creates one storage account per environment, and
nothing about the storage/compute split changes that.

## Container image and registry
See `container-image-security.md` for the non-negotiable build/runtime
security rules (non-root user, no Docker socket, no privileged mode,
multi-stage builds, pinned base image, no baked-in secrets, image
scanning in CI) every Dockerfile in this repo follows, starting with this
one.

The auth API's Dockerfile bases on an official **Bun** image (e.g.
`oven/bun`). The HTTP layer runs on **Elysia** (a Bun-native web
framework), not a hand-rolled router — this backend is expected to grow
well beyond the single `/auth/sign-in` endpoint over time (more routes as
features arrive), and Elysia's routing/plugin/validation conventions are
what keep adding each new endpoint low-friction rather than re-deriving
request parsing and route matching by hand as the surface grows. Elysia
is itself a Bun package with no separate runtime dependency, so it adds
no new base image or deployment concern — only a dependency in
`package.json`. Elysia sits entirely in the HTTP-adapter layer
(`development-guidelines.md`'s separation-of-concerns rule): the pure
domain logic (token verification, the allow/deny decision, relay-token
construction) has zero Elysia import, so it stays exactly as
fast-unit-testable as before — only the thin routing/wiring layer knows
Elysia exists. The built image is pushed to **GitHub Container Registry
(`ghcr.io`)**, not Azure Container Registry: ACR has no always-free SKU
(another "no free option" case like Key Vault/Storage in the table
above), while GHCR is already free for this repo within GitHub's own
limits and keeps the registry in the same place as the CI that builds
it. The infra-deploy workflow (below) builds and pushes the image, then
Pulumi's Container App resource references the `ghcr.io` image tag and
is given pull credentials (a GitHub PAT scoped to `read:packages`,
stored in Key Vault or as a Container App secret) to fetch it.

## CI integration (GitHub Actions)
This covers deploy-related CI only. The PR-time verification gate (build/
lint/test across both the iOS and backend stacks via the single
`scripts/verify.sh` command) is a separate, cross-stack concern — see
implementation-guidance.md's "Verification" section.

One deploy workflow, `.github/workflows/deploy.yml` (built in the same PR
as issues #11+#12 — see `pulumi-deploy-workflow-design.md` for the full
pipeline design), covers both infra apply and allowlist publish — there is
deliberately no separate allowlist-publish workflow:

- **Infra deploy**: an idempotent state-backend bootstrap (see "The
  bootstrap chicken-and-egg" above) first, then `pulumi preview`, then a
  gated `pulumi up`, against `storage` and then `compute`. **Manual-only**:
  the workflow's sole trigger is `workflow_dispatch` (choosing stack
  `dev`/`prod` and `preview`/`up`) — there is no automatic `push`-to-`main`
  trigger, so every run including bootstrap and `preview` is kicked off on
  demand by a human, never as a side effect of a commit landing on `main`.
  `pulumi up` against `prod` additionally sits behind a GitHub Environment
  (`prod`) with a required-reviewer protection rule — a one-time manual
  repo-configuration prerequisite (Settings → Environments), not
  something a workflow file can itself declare. Pulumi itself needs two
  kinds of Azure access, both via **OIDC workload identity federation**
  (`azure/login` with a federated credential tied to this GitHub repo/
  workflow and, per environment, its GitHub Environment name) rather
  than a long-lived Azure secret stored in GitHub:
  - Credentials to **log in to the state backend** (the storage account).
  - Credentials to **manage the actual resources** the stack declares.

- **Allowlist publish** (auth-design.md's "Allowlist: just a set of
  emails") rides along on `storage`'s own `pulumi preview`/`up`, rather
  than being a separate manually-triggered workflow: `deploy.yml`'s
  `storage-preview`/`storage-up` jobs thread the `FAMILY_ALLOWED_EMAILS`
  GitHub secret into the Pulumi program as `allowedEmails`, a plain,
  untransformed pass-through, via the shared
  `.github/actions/pulumi-stack-op` composite action's named
  `allowed-emails` input — one of several such named inputs (alongside
  `github-registry-pull-token`, `api-image-tag`, `relay-image-tag` for
  `compute`), each explicit about which real Pulumi config key it sets,
  rather than a generic blob. Internally the composite action sets each
  via a plain `pulumi config set [--secret]` CLI line (not `pulumi/
  actions`' own `config-map` YAML-blob input — see that composite
  action's comments for why: `config-map` is parsed as YAML, and a
  multiline value there corrupted the parse, the exact footgun this
  mechanism avoids by construction). `storage`'s own code
  (`source/backend/infra/storage/src/key-vault.ts`) writes it into Key
  Vault as a normal `keyvault.Secret` named `allowed-emails`. This needs
  no separate `workflow_dispatch`, no new vault-name secret, and no new
  Key Vault RBAC grant: a Pulumi-managed `keyvault.Secret` is an
  ARM/management-plane resource, the exact same authorization path as
  every other resource `storage` already applies under the Contributor
  role its OIDC principal holds — unlike the data-plane `az keyvault
  secret set` CLI call an earlier draft of this design used (and which
  would have needed an extra data-plane RBAC grant the Contributor role
  doesn't cover). Membership changes by updating `FAMILY_ALLOWED_EMAILS`
  and re-running `deploy.yml` (`action=up`) for the affected environment.

**Scope note:** building the Bun image and pushing it to `ghcr.io` is
*not* part of this workflow, despite being bundled with "infra deploy"
above — it's deferred to whichever PR implements the Pulumi program
itself (the Container App resource needs the image tag threaded into
Pulumi config, so the two are easier to get right together once that
program exists; building an image with nothing yet consuming its tag
is dead work today).

**Toolchain note:** Pulumi's `nodejs` language host runs the
TypeScript program via a real Node.js process, not `bun` — even though
`bun` is this repo's package manager for installing dependencies and
running scripts. The deploy workflow provisions Node via
`actions/setup-node` reading a repo-root `.nvmrc` (pinned to the
current Active LTS release), so the Node version executing the Pulumi
program in CI stays in sync with local development.

## Environments
A `dev` stack (own Key Vault/Web PubSub instance, own allowlist entries —
e.g. just the admin's own device for testing) and a `prod` stack (the real
family) are two separate Pulumi stacks against each of the two programs
above ("Pulumi program shape"), exactly the kind of separation Pulumi
stacks exist for. Promote a change by running it through `dev` first,
then `prod` — no shared mutable infrastructure between the two. Open
question: confirm at implementation
time whether Azure Web PubSub's Free (F1) grant is available per-resource
(so `dev` and `prod` can each have their own free instance) or scoped some
other way — see implementation-guidance.md.
