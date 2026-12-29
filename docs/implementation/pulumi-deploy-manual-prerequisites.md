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

## 6. The allowlist itself (expected gap until the items below are done)
The `allowed-emails` Key Vault secret this program creates is an **empty
slot** — its real value (the actual list of approved family emails) is
owned by a separate workflow, `.github/workflows/allowlist-publish.yml`
(`infrastructure-design.md`'s "CI integration" section, "Allowlist
publish"). Until that workflow's prerequisites below are satisfied and it
is run, every real sign-in will be rejected (nobody is on the allowlist
yet) even once the rest of this infrastructure is live. That's expected,
not a defect in this deploy.

## 7. Allowlist-publish workflow — GitHub secrets and Key Vault data-plane RBAC
- [ ] **`AZURE_KEYVAULT_NAME`** (per environment) — not yet set. The vault
      created above has a deterministic name, `ResourceNamer`'s
      `kv-familysync-<stack>` (e.g. `kv-familysync-dev`), but
      `allowlist-publish.yml` reads it from this GitHub Environment secret
      rather than re-deriving the naming convention in YAML. Set it to
      each stack's real vault name via `gh secret set AZURE_KEYVAULT_NAME
      --env <dev|prod>`.
- [ ] **`FAMILY_ALLOWED_EMAILS`** (per environment) — the flat
      newline-separated allowlist itself (auth-design.md). Not a one-time
      setup step so much as an ongoing one: re-set whenever family
      membership changes, then re-run the workflow.
- [ ] **Key Vault data-plane RBAC for the OIDC principal** (per
      environment) — not yet granted. The vault has
      `enableRbacAuthorization: true` (`key-vault.ts`), so `az keyvault
      secret set` is a **data-plane** call gated by Azure RBAC *data*
      roles, a different authorization path than the **management-plane**
      `Microsoft.KeyVault/vaults/secrets` ARM resource Pulumi itself
      writes through. The Contributor role granted in item #2 above does
      not include Key Vault data actions, so as provisioned today the
      OIDC principal gets `Forbidden` on this step. Grant it explicitly,
      scoped to the vault (not the whole subscription):
      ```
      az role assignment create \
        --role "Key Vault Secrets Officer" \
        --assignee "$AZURE_CLIENT_ID" \
        --scope "$(az keyvault show --name kv-familysync-<stack> --query id -o tsv)"
      ```
      A narrower role scoped to just the `allowed-emails` secret (the same
      ABAC-condition pattern `grantSecretRead` in
      `source/backend/infra/compute/src/rbac.ts` already uses for read
      access) would be tighter than vault-wide `Key Vault Secrets Officer`,
      but doing that through Pulumi needs the OIDC principal's object ID
      threaded in as stack config, which isn't wired up yet — left as a
      follow-up rather than done here by hand via the CLI command above.

## Once all of the above are done
A single `workflow_dispatch` of `deploy.yml` with `stack=dev` (or `prod`)
and `action=up` handles the rest in the right order automatically:
bootstrap state backend → build+push both images → `storage` preview+up →
`compute` preview+up (which only succeeds once `storage`'s real resources
exist — this is why one `up` dispatch, not two, is enough).
