// What every function here needs: browser access for the web app only, and a
// check of who is calling.

// The web app, and the local browser preview (flutter run -d chrome
// --web-port=5050). The Android app sends no Origin.
const WEB_ORIGINS = new Set([
  "https://mohammed-ifzal.github.io",
  "http://localhost:5050",
]);

export function reply(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

/** The signed-in user's id, or null. The platform's own JWT check also accepts
 *  the anon key, which ships inside the app, so the user is looked up here. */
export async function signedInUser(req: Request): Promise<string | null> {
  const authorization = req.headers.get("authorization");
  if (!authorization) return null;
  const res = await fetch(`${Deno.env.get("SUPABASE_URL")}/auth/v1/user`, {
    headers: {
      authorization,
      apikey: Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    },
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) {
    await res.body?.cancel();
    return null;
  }
  const id = (await res.json())?.id;
  return typeof id === "string" && id ? id : null;
}

/** Calls the project's own API as the service role. */
export function asService(
  method: string,
  path: string,
  body?: unknown,
): Promise<Response> {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  return fetch(`${Deno.env.get("SUPABASE_URL")}${path}`, {
    method,
    headers: {
      apikey: key,
      authorization: `Bearer ${key}`,
      "content-type": "application/json",
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(15_000),
  });
}

/** Wraps a handler with the CORS answers the web app needs. */
export function withCors(handle: (req: Request) => Promise<Response>) {
  return async (req: Request): Promise<Response> => {
    const origin = req.headers.get("origin") ?? "";
    const allowed = WEB_ORIGINS.has(origin);
    const res = allowed && req.method === "OPTIONS"
      ? new Response(null, { status: 204 })
      : await handle(req);
    res.headers.set("vary", "Origin");
    if (allowed) {
      res.headers.set("access-control-allow-origin", origin);
      res.headers.set("access-control-allow-methods", "POST");
      res.headers.set(
        "access-control-allow-headers",
        "authorization, apikey, content-type, x-client-info",
      );
      res.headers.set("access-control-expose-headers", "retry-after");
    }
    return res;
  };
}
