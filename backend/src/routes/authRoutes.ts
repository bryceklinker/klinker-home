import { Elysia } from "elysia";
import { createSigninHandler } from "../adapters/signinRoute";
import type { AppContext } from "../context";

export function createAuthRoutes(context: AppContext) {
  const signinHandler = createSigninHandler(context);
  return new Elysia({ name: "auth-routes" }).post("/auth/signin", ({ request }) =>
    signinHandler(request),
  );
}
