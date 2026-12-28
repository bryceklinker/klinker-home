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

Still needed:
- [ ] **`GHCR_PULL_TOKEN`** (both `dev` and `prod` environments) — a GitHub
      Personal Access Token scoped to `read:packages`, so the deployed
      Container Apps can pull the `auth-api`/`relay` images from
      `ghcr.io`. Create one at
      <https://github.com/settings/tokens> (classic, `read:packages` scope
      is sufficient — no other scopes needed), then:
      ```
      gh secret set GHCR_PULL_TOKEN --env dev
      gh secret set GHCR_PULL_TOKEN --env prod
      ```
      Without this, `compute`'s Container Apps will be created but unable
      to actually pull their images at runtime.

## 4. Apple Developer configuration
`appleAudience` in both `source/backend/infra/compute/Pulumi.dev.yaml` and
`Pulumi.prod.yaml` is currently the literal placeholder
`REPLACE_WITH_APPLE_SERVICES_ID` — Pulumi will happily apply this value,
but the real auth API will then reject every real sign-in, since Apple's
identity token's `aud` claim will never match a placeholder string.

- [ ] Confirm (or register) the iOS app's **Bundle Identifier** in the
      Apple Developer portal, with the **Sign in with Apple** capability
      enabled for it.
- [ ] **Important naming note:** despite the config key being named
      `appleAudience` (and the placeholder saying "Services ID"), this app
      only ever does the **native** Sign in with Apple flow (no web/JS
      flow) — per `auth-design.md`, a native identity token's `aud` claim
      is the app's **Bundle ID**, not a separate web Services ID. Set
      `appleAudience` to the exact Bundle ID registered above, matching the
      iOS Xcode project's own bundle identifier.
- [ ] Update both `Pulumi.dev.yaml` and `Pulumi.prod.yaml` with the real
      value (these are plain, non-secret config — commit the change
      normally, no `gh secret set` needed for this one).

## 5. `prod` environment protection
- [x] Already configured: the `prod` GitHub Environment has a
      `required_reviewers` protection rule (confirmed via
      `gh api repos/.../environments/prod`), so `pulumi up` against `prod`
      requires manual approval before it runs — no further action needed
      here.

## 6. The allowlist itself (expected gap, not a blocker)
The `allowed-emails` Key Vault secret this program creates is an **empty
slot** — its real value (the actual list of approved family emails) is
owned by a separate, not-yet-built allowlist-publish workflow
(`infrastructure-design.md`'s "CI integration" section, "Allowlist
publish"). Until that workflow exists and is run, every real sign-in will
be rejected (nobody is on the allowlist yet) even once the rest of this
infrastructure is live. That's expected, not a defect in this deploy.

## Once all of the above are done
A single `workflow_dispatch` of `deploy.yml` with `stack=dev` (or `prod`)
and `action=up` handles the rest in the right order automatically:
bootstrap state backend → build+push both images → `storage` preview+up →
`compute` preview+up (which only succeeds once `storage`'s real resources
exist — this is why one `up` dispatch, not two, is enough).
