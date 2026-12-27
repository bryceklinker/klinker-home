import type { z } from "zod";

export type ParseResult<T> = { ok: true; value: T } | { ok: false };

export function parseWithSchema<T>(schema: z.ZodType<T>, input: unknown): ParseResult<T> {
  const result = schema.safeParse(input);
  return result.success ? { ok: true, value: result.data } : { ok: false };
}
