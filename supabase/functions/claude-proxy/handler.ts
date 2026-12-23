// claude-proxy — passthrough to the Anthropic Messages API.
// The client sends a standard Messages API body; this function checks who is
// calling, limits what they can ask for, adds the API key and forwards it.
// No finance-specific logic, so other apps on this backend can reuse it.
//
// Deploy:   supabase functions deploy claude-proxy
// Secret:   supabase secrets set ANTHROPIC_API_KEY=...
//
// Only the logins in ALLOWED_USER_IDS (comma-separated user ids) may use it:
//           supabase secrets set ALLOWED_USER_IDS=...
// Without that secret nobody can. Each user also gets a fixed number of requests a day (table ai_usage, migration
// 010), so one account can't run up the bill.

import { asService, reply, signedInUser } from "../_shared/http.ts";

const ALLOWED_MODELS = new Set([
  "claude-haiku-4-5",
  "claude-haiku-5-5",
  "claude-sonnet-5",
  "claude-sonnet-5-6",
]);
const ALLOWED_FIELDS = [
  "model",
  "max_tokens",
  "system",
  "messages",
  "tools",
  "tool_choice",
  "output_config",
];
const MAX_TOKENS = 4096;
const MAX_BODY_CHARS = 400_000;

// Requests a day for each user. One question in Ask takes several requests
// while Claude looks things up; those follow-ups have their own, higher cap.
const DAILY_LIMIT = { parse: 40, ask: 20, step: 140 };
type Kind = keyof typeof DAILY_LIMIT;

/** Chat requests carry tools. A chat request ending in tool results continues
 *  a question that was already counted. */
export function kindOf(input: Record<string, unknown>): Kind {
  if (!Array.isArray(input.tools) || input.tools.length === 0) return "parse";
  const messages = Array.isArray(input.messages) ? input.messages : [];
  const content = messages[messages.length - 1]?.content;
  return Array.isArray(content) &&
      content.some((block) => block?.type === "tool_result")
    ? "step"
    : "ask";
}

function isAllowed(user: string): boolean {
  return (Deno.env.get("ALLOWED_USER_IDS") ?? "")
    .split(",").map((id) => id.trim()).filter(Boolean).includes(user);
}

async function takeQuota(user: string, kind: Kind): Promise<boolean> {
  const res = await asService("POST", "/rest/v1/rpc/take_ai_quota", {
    p_user: user,
    p_kind: kind,
    p_limit: DAILY_LIMIT[kind],
  });
  if (!res.ok) {
    await res.body?.cancel();
    throw new Error("quota");
  }
  return (await res.json()) === true;
}

export async function handle(req: Request): Promise<Response> {
  if (req.method !== "POST") return reply(405, { error: "POST only" });

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return reply(500, { error: "Proxy is not configured" });

  try {
    const user = await signedInUser(req);
    // Signed out or not on the list: the same answer, before anything is read.
    if (!user || !isAllowed(user)) return reply(403, { error: "ai_off" });

    const raw = await req.text();
    if (raw.length > MAX_BODY_CHARS) {
      return reply(413, { error: "Request too large" });
    }

    let input: Record<string, unknown>;
    try {
      input = JSON.parse(raw);
    } catch {
      return reply(400, { error: "Invalid JSON" });
    }
    if (input === null || typeof input !== "object") {
      return reply(400, { error: "Invalid JSON" });
    }
    if (!ALLOWED_MODELS.has(input.model as string)) {
      return reply(400, { error: "Model not allowed" });
    }
    // Client-side tools only; Anthropic-hosted tools carry a `type` and cost extra.
    const tools = input.tools;
    if (
      tools !== undefined &&
      (!Array.isArray(tools) ||
        tools.some((t) => t?.type !== undefined && t.type !== "custom"))
    ) {
      return reply(400, { error: "Tool not allowed" });
    }

    const body: Record<string, unknown> = {};
    for (const field of ALLOWED_FIELDS) {
      if (input[field] !== undefined) body[field] = input[field];
    }
    const requested = Number(input.max_tokens);
    body.max_tokens = requested > 0 ? Math.min(requested, MAX_TOKENS) : 1024;

    // Last check, so a rejected request doesn't use up the day.
    const kind = kindOf(input);
    if (!(await takeQuota(user, kind))) {
      return reply(429, { error: "daily_limit", kind });
    }

    const upstream = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "x-api-key": apiKey,
        "anthropic-version": "2023-06-01",
        "content-type": "application/json",
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(90_000),
    });
    const headers = new Headers({ "content-type": "application/json" });
    const retryAfter = upstream.headers.get("retry-after");
    if (retryAfter) headers.set("retry-after", retryAfter);
    return new Response(await upstream.text(), {
      status: upstream.status,
      headers,
    });
  } catch (e) {
    const name = e instanceof Error ? e.name : "Error";
    console.error("claude-proxy failed:", name);
    return name === "TimeoutError"
      ? reply(504, { error: "Upstream timed out" })
      : reply(502, { error: "Upstream unavailable" });
  }
}
