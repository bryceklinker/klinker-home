import { Elysia } from "elysia";
import { handleRelayMessage } from "@family-sync/core";
import type { RelayMessageDependencies } from "@family-sync/core";
import { parseWithSchema, RelayEnvelopeSchema } from "@family-sync/models";

const WEBHOOK_PATH = "/webhooks/web-pubsub";
const USER_EVENT_PREFIX = "azure.webpubsub.user.";

export function createWebPubSubController(deps: RelayMessageDependencies) {
  return new Elysia({ name: "web-pubsub-controller" })
    .options(WEBHOOK_PATH, ({ request }) => handlePreflight(request))
    .post(WEBHOOK_PATH, ({ request }) => handleEvent(deps, request));
}

function handlePreflight(request: Request): Response {
  const origin = request.headers.get("webhook-request-origin");
  if (!origin) return new Response(null, { status: 400 });
  return new Response(null, { status: 200, headers: { "WebHook-Allowed-Origin": "*" } });
}

async function handleEvent(
  deps: RelayMessageDependencies,
  request: Request,
): Promise<Response> {
  const type = request.headers.get("ce-type");
  const connectionId = request.headers.get("ce-connectionid");
  if (!type || !connectionId) return new Response(null, { status: 400 });

  if (type.startsWith(USER_EVENT_PREFIX)) {
    const ok = await handleUserMessage(deps, connectionId, request);
    if (!ok) return new Response(null, { status: 500 });
  }

  return new Response(null, { status: 200 });
}

async function handleUserMessage(
  deps: RelayMessageDependencies,
  connectionId: string,
  request: Request,
): Promise<boolean> {
  const body = await request.json().catch(() => null);
  const parsed = parseWithSchema(RelayEnvelopeSchema, body);
  if (!parsed.ok) return true;

  try {
    await handleRelayMessage(deps, { connectionId, envelope: parsed.value });
    return true;
  } catch {
    return false;
  }
}
