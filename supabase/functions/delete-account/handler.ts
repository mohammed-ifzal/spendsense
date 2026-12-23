// delete-account — removes the caller's rows and then their login.
// Only ever acts on the user the access token belongs to; the body just has to
// repeat the word the app asked them to type.
//
// Deploy:   supabase functions deploy delete-account

import { asService, reply, signedInUser } from "../_shared/http.ts";

export async function handle(req: Request): Promise<Response> {
  if (req.method !== "POST") return reply(405, { error: "POST only" });
  try {
    const user = await signedInUser(req);
    if (!user) return reply(401, { error: "Sign in first" });

    const body = await req.json().catch(() => null);
    if (body?.confirm !== "DELETE") {
      return reply(400, { error: "Not confirmed" });
    }

    // Rows first, in one transaction. If the login can't be removed after
    // that, calling this again finishes the job.
    const rows = await asService("POST", "/rest/v1/rpc/delete_user_data", {
      p_user: user,
    });
    await rows.body?.cancel();
    if (!rows.ok) {
      console.error("delete-account: rows", rows.status);
      return reply(502, { error: "Nothing was deleted" });
    }
    const login = await asService("DELETE", `/auth/v1/admin/users/${user}`);
    await login.body?.cancel();
    if (!login.ok && login.status !== 404) {
      console.error("delete-account: login", login.status);
      return reply(502, { error: "Data deleted, login still exists" });
    }
    return reply(200, { deleted: true });
  } catch (e) {
    console.error("delete-account failed:", e instanceof Error ? e.name : "");
    return reply(502, { error: "Try again" });
  }
}
