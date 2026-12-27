import { describe, expect, it } from "bun:test";
import { z } from "zod";
import { parseWithSchema } from "./parse-with-schema";

const NameSchema = z.object({ name: z.string() });

describe("parseWithSchema", () => {
  it("returns the parsed value when the input matches the schema", () => {
    expect(parseWithSchema(NameSchema, { name: "a" })).toEqual({
      ok: true,
      value: { name: "a" },
    });
  });

  it("returns a failure instead of throwing when the input does not match", () => {
    expect(parseWithSchema(NameSchema, { name: 1 })).toEqual({ ok: false });
  });
});
