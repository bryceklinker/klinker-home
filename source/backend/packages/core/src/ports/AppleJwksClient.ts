import type { JSONWebKeySet } from "jose";

export interface AppleJwksClient {
  fetchJwks(): Promise<JSONWebKeySet>;
}
