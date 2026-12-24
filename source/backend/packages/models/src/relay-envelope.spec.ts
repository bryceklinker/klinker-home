import { describe, expect, it } from "bun:test";
import { RelayEnvelopeSchema } from "./relay-envelope";

describe("RelayEnvelopeSchema", () => {
  it("accepts a well-formed envelope", () => {
    const result = RelayEnvelopeSchema.safeParse({
      type: "auth",
      payload: '{"token":"abc"}',
      timestamp: "2026-12-10T18:00:00.000Z",
    });

    expect(result.success).toBe(true);
  });

  it("rejects a missing type", () => {
    const result = RelayEnvelopeSchema.safeParse({
      payload: "{}",
      timestamp: "2026-12-10T18:00:00.000Z",
    });

    expect(result.success).toBe(false);
  });

  it("rejects an empty type", () => {
    const result = RelayEnvelopeSchema.safeParse({
      type: "",
      payload: "{}",
      timestamp: "2026-12-10T18:00:00.000Z",
    });

    expect(result.success).toBe(false);
  });

  it("rejects a non-string payload", () => {
    const result = RelayEnvelopeSchema.safeParse({
      type: "publish",
      payload: { not: "a string" },
      timestamp: "2026-12-10T18:00:00.000Z",
    });

    expect(result.success).toBe(false);
  });

  it("rejects a missing timestamp", () => {
    const result = RelayEnvelopeSchema.safeParse({
      type: "publish",
      payload: "{}",
    });

    expect(result.success).toBe(false);
  });
});
