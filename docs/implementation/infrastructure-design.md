# Infrastructure Design — Pulumi, Self-Managed State, CI Integration

> **Related feature(s):** none directly — this doc supports how `backend-relay-design.md` and `auth-design.md` get deployed, not a user-facing behavior itself.

The backend (auth API + relay, see backend-relay-design.md) is stood up
entirely as code with **Pulumi** — no manual click-ops provisioning. This
doc is the IaC design; it does not contain the actual Pulumi program (that
is written on whichever machine does implementation, same as the rest of
this repo's docs).

## Why Pulumi here, and the backend-storage decision
Pulumi is the chosen IaC tool (explicit requirement). Pulumi's own managed
service ("Pulumi Cloud") is explicitly **not** used for state storage —
instead, Pulumi's **self-managed backend** feature points state at a
storage location inside the chosen cloud provider itself:
- **Azure**: `pulumi login azblob://<container-name>`, backed by an Azure
  **Storage Account** + **Blob container** Pulumi manages state in.
- **Cloudflare**: Cloudflare **R2** is S3-API-compatible, so
  `pulumi login s3://<bucket>?endpoint=https://<account_id>.r2.cloudflarestorage.com&region=auto`
  works, backed by an R2 bucket, using R2 API tokens mapped to
  `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY`-shaped credentials (Pulumi's
  S3 backend doesn't know it's talking to R2 — it just speaks S3's API).

Either way, the state backend lives in the same cloud account as the
resources it describes, with no third-party Pulumi Cloud dependency.

## The bootstrap chicken-and-egg
Pulumi needs a storage location to log in to *before* it can manage
anything else — but that storage location (the blob container / R2 bucket)
is itself infrastructure. Resolve this with a tiny one-time bootstrap step
that is **not** part of the main Pulumi program:
- A short manual step (or a minimal separate script, implementer's call —
  not designed in depth here since it only ever runs once) creates just
  the storage account/container or R2 bucket, using the cloud CLI directly
  (`az storage account create ...` / `wrangler r2 bucket create ...` or the
  provider console).
- After that one-time bootstrap, every subsequent `pulumi login
  azblob://...` / `pulumi login s3://...` + `pulumi up` run (manually, or
  from CI) manages everything else — the Function App/Worker, Web
  PubSub/Durable Object config, Key Vault/KV namespace, and so on from
  backend-relay-design.md.
- Optionally, once bootstrapped, the storage account/bucket can itself be
  imported into the main Pulumi program's state (`pulumi import`) so it's
  tracked going forward too — not required, but tidy.

## Pulumi program shape
One Pulumi project/stack per environment (e.g. `dev`, `prod`), language
choice left to the implementer (TypeScript is a reasonable default to match
a Workers/Functions-based backend, but any Pulumi-supported language
works). Resources it manages, by provider (see backend-relay-design.md for
what each resource is *for*):

**Azure stack**
- Resource Group
- Key Vault (+ RBAC/access policy granting the Function App's managed
  identity read access to the allowlist secret)
- Azure Web PubSub service (+ hub configuration)
- Function App (or Container App) hosting the auth API, with its managed
  identity wired to Key Vault
- (The bootstrap Storage Account/container, optionally imported per above)

**Cloudflare stack**
- Workers (auth API Worker, relay Worker)
- Durable Object namespace binding (the relay's room/broker)
- Workers KV namespace (or Secrets Store) holding the allowlist and APNs
  tokens
- (The bootstrap R2 bucket, optionally imported per above)

## CI integration (GitHub Actions)
Two separate concerns, two workflows (design only — not written here):

1. **Allowlist publish** (auth-design.md) — reads the `FAMILY_ALLOWED_EMAILS`
   GitHub secret (a flat newline-separated list of allowed emails) and
   writes it into Key Vault / KV, independent of infra changes. Triggered
   manually (`workflow_dispatch`) whenever membership changes.
2. **Infra deploy** — on changes to the Pulumi program: `pulumi preview` on
   pull requests (so a plan is visible before merge), `pulumi up` on merge
   to the base branch. Needs two kinds of cloud access, both ideally via
   short-lived credentials rather than long-lived secrets:
   - Credentials to **log in to the state backend** (storage account
     key/SAS for Azure, or R2 API token for Cloudflare).
   - Credentials to **manage the actual resources** the stack declares.

   **Azure**: both of the above can go through **OIDC workload identity
   federation** (`azure/login` with a federated credential tied to this
   GitHub repo/workflow) — no long-lived Azure secret needs to be stored in
   GitHub at all.

   **Cloudflare**: store a scoped **API token** as a GitHub secret for
   `pulumi up`'s resource management, and a separate R2 API token (also a
   GitHub secret) for the state backend login — Cloudflare's GitHub OIDC
   federation support should be re-checked at implementation time; as of
   this design, a stored API token is the pragmatic default.

## Environments
A `dev` stack (own Key Vault/KV, own relay instance, own allowlist entries
— e.g. just the admin's own device for testing) and a `prod` stack (the
real family) are two separate Pulumi stacks against the same program,
exactly the kind of separation Pulumi stacks exist for. Promote a change by
running it through `dev` first, then `prod` — no shared mutable
infrastructure between the two.
