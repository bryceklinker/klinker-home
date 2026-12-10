export type AppDeps = {
  signinHandler: (request: Request) => Promise<Response>;
};

export function createApp(deps: AppDeps): (request: Request) => Promise<Response> {
  return async (request: Request) => {
    if (request.method === "POST" && new URL(request.url).pathname === "/auth/signin") {
      return deps.signinHandler(request);
    }
    return new Response(null, { status: 404 });
  };
}
