import { Elysia } from "elysia";

export type AppDeps = {
  signinHandler: (request: Request) => Promise<Response>;
};

export function createApp(deps: AppDeps): (request: Request) => Promise<Response> {
  const elysia = new Elysia()
    .post("/auth/signin", ({ request }) => deps.signinHandler(request))
    .onError(({ code }) => {
      if (code === "NOT_FOUND") return new Response(null, { status: 404 });
    });
  return (request: Request) => elysia.handle(request);
}
