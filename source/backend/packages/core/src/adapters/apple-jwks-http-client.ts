import { createCache } from "cache-manager";
import type { Cache } from "cache-manager";
import type { JSONWebKeySet } from "jose";
import type { AppleJwksClient } from "../ports/apple-jwks-client";

const APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys";
const DEFAULT_MAX_AGE_SECONDS = 60;
const CACHE_KEY = "apple-jwks";

export class AppleJwksHttpClient implements AppleJwksClient {
  private readonly cache: Cache = createCache();

  async fetchJwks(): Promise<JSONWebKeySet> {
    const cached = await this.cache.get<JSONWebKeySet>(CACHE_KEY);
    if (cached) return cached;
    return this.fetchAndCache();
  }

  private async fetchAndCache(): Promise<JSONWebKeySet> {
    const response = await fetch(APPLE_JWKS_URL);
    if (!response.ok) {
      throw new Error(`Failed to fetch Apple JWKS: ${response.status}`);
    }
    const jwks = (await response.json()) as JSONWebKeySet;
    const maxAgeSeconds = parseMaxAge(response.headers.get("cache-control"));
    await this.cache.set(CACHE_KEY, jwks, maxAgeSeconds * 1000);
    return jwks;
  }
}

export function parseMaxAge(cacheControl: string | null): number {
  const match = cacheControl?.match(/max-age=(\d+)/);
  return match ? Number(match[1]) : DEFAULT_MAX_AGE_SECONDS;
}
