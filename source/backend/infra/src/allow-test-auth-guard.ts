const ALLOWED_STACK = "dev";

export interface TestAuthEnvVars {
  readonly ALLOW_TEST_AUTH: "true";
  readonly TEST_AUTH_SECRET: string;
}

/**
 * The hard, structural half of the ALLOW_TEST_AUTH guard: no amount of
 * stack config can talk this function into handing out test-auth env vars
 * for a stack whose name isn't literally "dev" -- it throws instead of
 * defaulting to off, so a future caller can't silently get "disabled" when
 * it actually meant "refused".
 */
export function resolveTestAuthEnv(
  stackName: string,
  requested: boolean,
  testAuthSecret: string | undefined,
): TestAuthEnvVars | null {
  if (!requested) return null;

  if (stackName !== ALLOWED_STACK) {
    throw new Error(
      `ALLOW_TEST_AUTH was requested for stack "${stackName}", but it may only ever be enabled on the "${ALLOWED_STACK}" stack`,
    );
  }

  if (!testAuthSecret) {
    throw new Error(
      `ALLOW_TEST_AUTH was requested for the "${ALLOWED_STACK}" stack, but no TEST_AUTH_SECRET is available to hand out`,
    );
  }

  return { ALLOW_TEST_AUTH: "true", TEST_AUTH_SECRET: testAuthSecret };
}
