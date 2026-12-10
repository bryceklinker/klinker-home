import { FetchInterceptor } from "@mswjs/interceptors/fetch/web";
import type { HttpRequestEventMap, Interceptor } from "@mswjs/interceptors";
import type { WebSocketEventMap } from "@mswjs/interceptors/WebSocket";
import type { RequestHandler } from "msw";
import { AsyncHandlersController } from "msw/node";
import { InterceptorSource, defineNetwork } from "msw/experimental";
import { afterAll, afterEach, beforeAll } from "bun:test";

/**
 * msw/node's setupServer() hardcodes a Node interceptor preset that includes
 * ClientRequestInterceptor, which patches low-level `net`/`tls` socket
 * internals (e.g. `tls.TLSSocket.prototype._wrapHandle`) to observe HTTP
 * traffic. Bun's `net`/`tls` modules don't fully replicate those Node
 * internals, so that patch throws under `bun test` before any request is
 * even made. Bun's global `fetch` also isn't implemented on top of Node's
 * `http` module the way Node's own `fetch` is, so the Node-targeted
 * FetchInterceptor (which shares that same socket-level plumbing) fails too.
 *
 * The fix: build our own minimal server using msw's public (if labeled
 * "experimental") `defineNetwork`/`InterceptorSource` API with only the
 * *browser*-targeted FetchInterceptor (`@mswjs/interceptors/fetch/web`),
 * which patches `globalThis.fetch` directly and has no Node socket-layer
 * dependency — exactly the shape of interception Bun's native fetch needs.
 * Verified this actually intercepts (not a no-op): an unmocked host still
 * produces a real DNS failure, and a registered handler is genuinely
 * invoked for a matching request.
 */
type HttpOrWebSocketInterceptor = Interceptor<HttpRequestEventMap | WebSocketEventMap>;

function setupServerForBun(...initialHandlers: RequestHandler[]) {
  const handlersController = new AsyncHandlersController(initialHandlers);
  // InterceptorSource's type declares interceptors as
  // Interceptor<HttpRequestEventMap | WebSocketEventMap>, but FetchInterceptor
  // is concretely typed as Interceptor<HttpRequestEventMap>. TypeScript's
  // generic classes are invariant where private fields depend on the type
  // parameter, so the narrower instantiation isn't assignable to the wider
  // one even though it's a safe subtype at runtime — hence the cast.
  const interceptors = [new FetchInterceptor() as unknown as HttpOrWebSocketInterceptor];
  const network = defineNetwork({
    sources: [new InterceptorSource({ interceptors })],
    handlers: handlersController,
    context: { quiet: true },
  });
  return {
    listen: () => network.enable(),
    resetHandlers: network.resetHandlers.bind(network),
    close: () => network.disable(),
    use: network.use.bind(network),
  };
}

export const server = setupServerForBun();

beforeAll(() => server.listen());
afterEach(() => server.resetHandlers());
afterAll(() => server.close());
