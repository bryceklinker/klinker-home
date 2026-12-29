// Key Vault secret names -- shared between storage (creates/holds them)
// and compute (references them via keyVaultUrl + RBAC conditions) so the
// two never drift apart.

// Value owned by the separate allowlist-publish workflow (auth-design.md)
// -- storage never writes it, only creates the vault that holds it.
export const ALLOWLIST_SECRET_NAME = "allowed-emails";
export const RELAY_TOKEN_SIGNING_KEY_SECRET_NAME = "relay-token-signing-key";
export const TEST_AUTH_SECRET_NAME = "test-auth-secret";
