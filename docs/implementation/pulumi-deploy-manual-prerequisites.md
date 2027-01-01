# Pulumi deploy — manual prerequisites checklist

A runbook of the one-time, by-hand steps a human has to do before
`.github/workflows/deploy.yml` (`workflow_dispatch`, `action=up`) can
successfully stand up the `storage` and `compute` Pulumi stacks for a given
environment (`dev` or `prod`). Everything else — state-backend bootstrap,
stack creation, image build/push, the actual resource apply — is automated;
these are the parts that genuinely can't be, because they require a human's
own credentials, a human decision, or a one-time repo/Azure/Apple
configuration action.

Status below reflects what's already confirmed done on this repo as of this
checklist's creation (see the PR that added it) — re-check before assuming
it still holds, especially for `prod`, which has had less real traffic
through it than `dev`.

## 1. Azure OIDC login (per environment: `dev`, `prod`)
- [x] **`dev`** — confirmed working live: `azure/login` succeeds via OIDC
      workload identity federation.
- [ ] **`prod`** — `AZURE_CLIENT_ID`/`AZURE_TENANT_ID`/`AZURE_SUBSCRIPTION_ID`
      secrets exist in the `prod` GitHub Environment, but a live OIDC login
      against `prod` has not actually been exercised yet. Confirm the Azure
      AD app registration's federated credential has a subject matching
      this repo + the `prod` GitHub Environment specifically (a credential
      scoped to `dev`'s subject won't also work for `prod` — each
      environment typically needs its own federated credential, or one
      scoped broadly enough to cover both).

## 2. Azure RBAC — the OIDC service principal needs real permissions
- [x] **`dev`** — confirmed working live: the service principal can create
      a resource group and the resources inside it (this was the
      `AuthorizationFailed` issue surfaced and fixed during initial
      rollout).
- [ ] **`prod`** — grant the same OIDC app registration's service principal
      a role with write access over the `prod` subscription/resource groups
      (Contributor is simplest, or scope tighter per-resource-group if
      preferred) via Azure Portal → subscription → **Access control (IAM)**
      → **Add role assignment**. Without this, `prod`'s first `pulumi up`
      will fail the same way `dev`'s first attempt did.

## 3. GitHub Actions secrets
Already set, confirmed via `gh secret list --env <dev|prod>`:
- [x] `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` — both environments.
- [x] `PULUMI_CONFIG_PASSPHRASE` — both environments. **Generated randomly
      and never saved outside GitHub's secret store** — GitHub secrets are
      write-only, so there is no copy to recover if lost. This is fine for
      CI-only use; if you ever need to run `pulumi` locally against these
      stacks, you'll need to set (and this time keep) your own value, then
      update the GitHub secret to match.

- [x] **`GHCR_PULL_TOKEN`** — confirmed set via `gh secret list`, both
      `dev` and `prod` environments. No further action needed here.

## 4. Apple Developer configuration
- [x] `appleAudience` is now set to the real value, `com.klinker.familysync`
      (the `FamilySync` target's `PRODUCT_BUNDLE_IDENTIFIER` in
      `source/frontend/project.yml`), in both
      `source/backend/infra/compute/Pulumi.dev.yaml` and `Pulumi.prod.yaml`.
      This app only ever does the **native** Sign in with Apple flow (no
      web/JS flow), so per `auth-design.md` the identity token's `aud`
      claim is the app's Bundle ID, not a separate web Services ID —
      confirmed that's what's set here.
- [ ] Still outstanding: confirm (or register) `com.klinker.familysync` in
      the Apple Developer portal with the **Sign in with Apple** capability
      enabled for it. This is the one piece that requires an actual Apple
      Developer account action, not just a config value.

## 5. `prod` environment protection
- [x] Already configured: the `prod` GitHub Environment has a
      `required_reviewers` protection rule (confirmed via
      `gh api repos/.../environments/prod`), so `pulumi up` against `prod`
      requires manual approval before it runs — no further action needed
      here.

## 6. The allowlist itself (expected gap until `FAMILY_ALLOWED_EMAILS` is set)
- [ ] **`FAMILY_ALLOWED_EMAILS`** (per environment) — not yet set. The
      flat, comma-separated allowlist itself (auth-design.md). No
      separate publish workflow or extra RBAC grant is needed: `storage`'s
      Pulumi program threads this GitHub secret straight in as the
      `allowedEmails` config value (`deploy.yml`'s
      `storage-preview`/`storage-up` jobs, via the shared composite
      action's named `allowed-emails` input — a plain `pulumi config set
      --secret` CLI line, the same named-input shape as
      `github-registry-pull-token` in item #3) and writes it into Key
      Vault itself as a normal
      `keyvault.Secret` (`source/backend/infra/storage/src/key-vault.ts`),
      the exact same management-plane resource type/authorization path as
      every other secret this program creates — covered by the
      Contributor role already granted in item #2. Until this secret is
      set and `deploy.yml` is run (`action=up`) against `storage`, every
      real sign-in will be rejected (nobody is on the allowlist yet), even
      once the rest of this infrastructure is live. That's expected, not
      a defect in this deploy. Not a one-time setup step so much as an
      ongoing one: re-set whenever family membership changes, then
      re-run `deploy.yml`.

## Once all of the above are done
A single `workflow_dispatch` of `deploy.yml` with `stack=dev` (or `prod`)
and `action=up` handles the rest in the right order automatically:
bootstrap state backend → build+push both images → `storage` preview+up →
`compute` preview+up (which only succeeds once `storage`'s real resources
exist — this is why one `up` dispatch, not two, is enough).
