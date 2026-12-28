const ALLOWED_STACK = "dev";

export interface TestAuthEnvVars {
  readonly ALLOW_TEST_AUTH: "true";
  readonly TEST_AUTH_SECRET: string;
}

// Throws rather than defaulting to off, so a caller can't mistake
// "refused" for "disabled" -- the one place in this program that can
// ever wire ALLOW_TEST_AUTH onto a Container App.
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
