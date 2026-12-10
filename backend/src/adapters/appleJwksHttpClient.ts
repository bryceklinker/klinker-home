import type { JSONWebKeySet } from "jose";
import type { AppleJwksClient } from "../ports/AppleJwksClient";

const APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys";
const DEFAULT_MAX_AGE_SECONDS = 60;

type CachedJwks = { jwks: JSONWebKeySet; expiresAt: number };

export function createAppleJwksHttpClient(
  fetchFn: typeof fetch = fetch,
  clock: () => Date = () => new Date(),
): AppleJwksClient {
  let cached: CachedJwks | null = null;

  return {
    async fetchJwks(): Promise<JSONWebKeySet> {
      const now = clock().getTime();
      if (cached && now < cached.expiresAt) return cached.jwks;
      cached = await fetchAndCache(fetchFn, clock);
      return cached.jwks;
    },
  };
}

async function fetchAndCache(
  fetchFn: typeof fetch,
  clock: () => Date,
): Promise<CachedJwks> {
  const response = await fetchFn(APPLE_JWKS_URL);
  if (!response.ok) {
    throw new Error(`Failed to fetch Apple JWKS: ${response.status}`);
  }
  const jwks = (await response.json()) as JSONWebKeySet;
  const maxAgeSeconds = parseMaxAge(response.headers.get("cache-control"));
  return { jwks, expiresAt: clock().getTime() + maxAgeSeconds * 1000 };
}

function parseMaxAge(cacheControl: string | null): number {
  const match = cacheControl?.match(/max-age=(\d+)/);
  return match ? Number(match[1]) : DEFAULT_MAX_AGE_SECONDS;
}
