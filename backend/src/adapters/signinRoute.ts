import { z } from "zod";
import { verifyAppleIdentityToken } from "../domain/appleIdentityToken";
import { normalizeEmail } from "../domain/email";
import { buildRelayTokenClaims, signRelayToken } from "../domain/relayToken";
import type { AppleJwksClient } from "../ports/AppleJwksClient";
import type { AllowlistSource } from "../ports/AllowlistSource";
import type { SigningKeyProvider } from "../ports/SigningKeyProvider";

const signinRequestBodySchema = z.object({
  identityToken: z.string().min(1),
});

export type SigninHandlerDeps = {
  jwksClient: AppleJwksClient;
  allowlistSource: AllowlistSource;
  signingKeyProvider: SigningKeyProvider;
  issuer: string;
  audience: string;
  familyId: string;
  tokenTtlSeconds: number;
  clock?: () => Date;
};

export function createSigninHandler(
  deps: SigninHandlerDeps,
): (request: Request) => Promise<Response> {
  return async (request: Request) => {
    const identityToken = await readIdentityToken(request);
    if (!identityToken) return rejectResponse();

    const claims = await verifyIdentity(deps, identityToken);
    if (!claims) return rejectResponse();

    const allowed = await deps.allowlistSource.isAllowed(normalizeEmail(claims.email));
    if (!allowed) return rejectResponse();

    return issueRelayTokenResponse(deps, claims.sub);
  };
}

async function readIdentityToken(request: Request): Promise<string | null> {
  const body = await request.json().catch(() => null);
  const result = signinRequestBodySchema.safeParse(body);
  return result.success ? result.data.identityToken : null;
}

async function verifyIdentity(deps: SigninHandlerDeps, token: string) {
  const jwks = await deps.jwksClient.fetchJwks();
  const now = deps.clock?.() ?? new Date();
  return verifyAppleIdentityToken(token, jwks, {
    issuer: deps.issuer,
    audience: deps.audience,
    now,
  });
}

async function issueRelayTokenResponse(deps: SigninHandlerDeps, sub: string) {
  const now = deps.clock?.() ?? new Date();
  const relayClaims = buildRelayTokenClaims(
    sub,
    deps.familyId,
    now,
    deps.tokenTtlSeconds,
  );
  const signingKey = await deps.signingKeyProvider.getSigningKey();
  const relayToken = await signRelayToken(relayClaims, signingKey);
  const expiresAt = new Date(relayClaims.exp * 1000).toISOString();
  return Response.json({ relayToken, expiresAt });
}

function rejectResponse(): Response {
  return new Response(null, { status: 403 });
}
