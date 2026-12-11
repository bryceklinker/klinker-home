import type { JSONWebKeySet } from "jose";
import type { AppleJwksClient } from "../ports/AppleJwksClient";

const APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys";
const DEFAULT_MAX_AGE_SECONDS = 60;

type CachedJwks = { jwks: JSONWebKeySet; expiresAt: number };

export class AppleJwksHttpClient implements AppleJwksClient {
  private cached: CachedJwks | null = null;

  constructor(private readonly clock: () => Date = () => new Date()) {}

  async fetchJwks(): Promise<JSONWebKeySet> {
    const now = this.clock().getTime();
    if (this.cached && now < this.cached.expiresAt) return this.cached.jwks;
    this.cached = await this.fetchAndCache();
    return this.cached.jwks;
  }

  private async fetchAndCache(): Promise<CachedJwks> {
    const response = await fetch(APPLE_JWKS_URL);
    if (!response.ok) {
      throw new Error(`Failed to fetch Apple JWKS: ${response.status}`);
    }
    const jwks = (await response.json()) as JSONWebKeySet;
    const maxAgeSeconds = parseMaxAge(response.headers.get("cache-control"));
    return { jwks, expiresAt: this.clock().getTime() + maxAgeSeconds * 1000 };
  }
}

function parseMaxAge(cacheControl: string | null): number {
  const match = cacheControl?.match(/max-age=(\d+)/);
  return match ? Number(match[1]) : DEFAULT_MAX_AGE_SECONDS;
}
