// deno test --allow-env supabase/functions/functions_test.ts
// Both functions with every network call faked.
import { handle as proxy, kindOf } from "./claude-proxy/handler.ts";
import { handle as remove } from "./delete-account/handler.ts";
import { withCors } from "./_shared/http.ts";

for (
  const [k, v] of Object.entries({
    SUPABASE_URL: "http://sb.test",
    SUPABASE_ANON_KEY: "anon",
    SUPABASE_SERVICE_ROLE_KEY: "service",
    ANTHROPIC_API_KEY: "key",
    ALLOWED_USER_IDS: "u1, u3",
  })
) Deno.env.set(k, v);

type Call = { url: string; method: string; body: string; auth: string };
let calls: Call[] = [];
function fake(answers: Record<string, [number, unknown]>) {
  calls = [];
  globalThis.fetch = ((url: string, init: RequestInit = {}) => {
    calls.push({
      url,
      method: init.method ?? "GET",
      body: String(init.body ?? ""),
      auth: new Headers(init.headers).get("authorization") ?? "",
    });
    const hit = Object.entries(answers).find(([part]) => url.includes(part));
    if (!hit) throw new Error(`unexpected call to ${url}`);
    return Promise.resolve(
      new Response(hit[1][1] === null ? null : JSON.stringify(hit[1][1]), { status: hit[1][0] }),
    );
  }) as typeof fetch;
}
function same(a: unknown, b: unknown) {
  if (JSON.stringify(a) !== JSON.stringify(b)) {
    throw new Error(`${JSON.stringify(a)} is not ${JSON.stringify(b)}`);
  }
}
const post = (body: unknown, headers: Record<string, string> = {}) =>
  new Request("http://fn.test", {
    method: "POST",
    headers: { authorization: "Bearer user-token", ...headers },
    body: JSON.stringify(body),
  });
const user: [number, unknown] = [200, { id: "u1" }];
const sentence = {
  model: "claude-haiku-4-5",
  messages: [{ role: "user", content: "chai 20" }],
};
const tools = [{ name: "get_balances", input_schema: {} }];
const toolResult = {
  role: "user",
  content: [{ type: "tool_result", tool_use_id: "t", content: "{}" }],
};

Deno.test("requests are counted under the right kind", () => {
  same(kindOf(sentence), "parse");
  same(kindOf({ ...sentence, tools }), "ask");
  same(kindOf({ messages: [toolResult], tools }), "step");
  same(kindOf({ messages: [toolResult] }), "parse");
});

Deno.test("under the limit: counted once, then forwarded", async () => {
  fake({ "/auth/v1/user": user, take_ai_quota: [200, true], anthropic: [200, { ok: 1 }] });
  same((await proxy(post(sentence))).status, 200);
  same(calls.map((c) => c.url.split("/").pop()), ["user", "take_ai_quota", "messages"]);
  same(JSON.parse(calls[1].body), { p_user: "u1", p_kind: "parse", p_limit: 40 });
  same(calls[1].auth, "Bearer service");
});

Deno.test("over the limit: 429 and Claude is never called", async () => {
  fake({ "/auth/v1/user": user, take_ai_quota: [200, false] });
  const res = await proxy(post({ ...sentence, tools }));
  same([res.status, await res.json()], [429, { error: "daily_limit", kind: "ask" }]);
});

Deno.test("if the count fails, nothing is forwarded", async () => {
  fake({ "/auth/v1/user": user, take_ai_quota: [500, {}] });
  same((await proxy(post(sentence))).status, 502);
});

Deno.test("a rejected request doesn't use up the day", async () => {
  fake({ "/auth/v1/user": user });
  same((await proxy(post({ ...sentence, model: "other" }))).status, 400);
});

Deno.test("not on the list: AI is off, nothing counted, Claude never called", async () => {
  fake({ "/auth/v1/user": [200, { id: "u2" }] });
  const res = await proxy(post(sentence));
  same([res.status, await res.json()], [403, { error: "ai_off" }]);
  same(calls.length, 1);
});

Deno.test("no list set: AI is off for everyone", async () => {
  const list = Deno.env.get("ALLOWED_USER_IDS")!;
  for (const value of ["", " , "]) {
    Deno.env.set("ALLOWED_USER_IDS", value);
    fake({ "/auth/v1/user": user });
    same((await proxy(post(sentence))).status, 403);
  }
  Deno.env.set("ALLOWED_USER_IDS", list);
});

Deno.test("signed out: refused by both", async () => {
  fake({ "/auth/v1/user": [401, {}] });
  same((await proxy(post(sentence))).status, 403);
  same((await remove(post({ confirm: "DELETE" }))).status, 401);
});

Deno.test("delete needs the word, and touches only the caller", async () => {
  fake({ "/auth/v1/user": user });
  same((await remove(post({ confirm: "delete", user: "u2" }))).status, 400);
  fake({ "/auth/v1/user": user, delete_user_data: [204, null], "/admin/users/": [200, {}] });
  same((await remove(post({ confirm: "DELETE", user: "u2" }))).status, 200);
  same(JSON.parse(calls[1].body), { p_user: "u1" });
  same([calls[2].method, calls[2].url], ["DELETE", "http://sb.test/auth/v1/admin/users/u1"]);
});

Deno.test("if the rows can't be deleted, the login stays", async () => {
  fake({ "/auth/v1/user": user, delete_user_data: [500, {}] });
  same((await remove(post({ confirm: "DELETE" }))).status, 502);
  same(calls.length, 2);
});

Deno.test("only the web app's origin gets CORS headers", async () => {
  const f = withCors(() => Promise.resolve(new Response("x")));
  const from = async (origin: string) =>
    (await f(new Request("http://fn.test", { method: "OPTIONS", headers: { origin } })))
      .headers.get("access-control-allow-origin");
  same(await from("https://mohammed-ifzal.github.io"), "https://mohammed-ifzal.github.io");
  same(await from("https://evil.test"), null);
});
