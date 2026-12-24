import { HttpResponse, delay, http } from "msw";
import { server } from "./server";

type HttpMethod = "get" | "post" | "put" | "delete" | "patch" | "options" | "head";

export type MockHttpResponseOptions = {
  method?: HttpMethod;
  body?: unknown;
  status?: number;
  headers?: Record<string, string>;
  delayMs?: number;
};

export function mockHttpResponse(
  url: string,
  options: MockHttpResponseOptions = {},
): void {
  const method = options.method ?? "get";
  server.use(
    http[method](url, async () => {
      if (options.delayMs !== undefined) await delay(options.delayMs);
      return HttpResponse.json(options.body ?? null, {
        status: options.status ?? 200,
        headers: options.headers,
      });
    }),
  );
}
