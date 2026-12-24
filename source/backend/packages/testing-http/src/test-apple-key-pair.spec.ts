import { describe, expect, it } from "bun:test";
import { jwtVerify } from "jose";
import { createTestAppleKeyPair } from "./test-apple-key-pair";

describe("createTestAppleKeyPair", () => {
  it("produces a JWKS and a signToken function whose tokens verify against that JWKS", async () => {
    const keyPair = await createTestAppleKeyPair();

    const token = await keyPair.signToken({ sub: "apple-sub-123" });
    const keySet = (await import("jose")).createLocalJWKSet(keyPair.jwks);
    const { payload } = await jwtVerify(token, keySet);

    expect(payload.sub).toBe("apple-sub-123");
  });

  it("produces independent key pairs across calls (different kid-sharing is not required, but the keys differ)", async () => {
    const first = await createTestAppleKeyPair();
    const second = await createTestAppleKeyPair();

    const tokenFromFirst = await first.signToken({ sub: "x" });

    const secondKeySet = (await import("jose")).createLocalJWKSet(second.jwks);
    await expect(jwtVerify(tokenFromFirst, secondKeySet)).rejects.toThrow();
  });
});
