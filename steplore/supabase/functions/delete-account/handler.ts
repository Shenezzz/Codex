import { createClient } from "npm:@supabase/supabase-js@2.95.3";

const reply = (status: number, data: unknown) =>
  Response.json(data, { status, headers: { "Cache-Control": "no-store" } });
const authOptions = {
  auth: {
    persistSession: false,
    autoRefreshToken: false,
    detectSessionInUrl: false,
  },
};

export async function deleteAccount(
  request: Request,
  config: { url: string; publicKey: string; serviceKey: string },
  fetcher: typeof fetch = fetch,
): Promise<Response> {
  if (request.method !== "POST") {
    return reply(405, { error: "Method not allowed" });
  }
  const token = request.headers.get("Authorization")?.match(/^Bearer (\S+)$/i)
    ?.[1];
  if (!token) return reply(401, { error: "Sign in required" });
  try {
    const { url, publicKey, serviceKey } = config;
    const admin = createClient(url, serviceKey, {
      ...authOptions,
      global: { fetch: fetcher },
    });
    const { data: { user }, error } = await admin.auth.getUser(token);
    if (error || !user?.email || !user.email_confirmed_at) {
      return reply(401, { error: "Sign in with a confirmed email" });
    }
    // Bound the streamed input even when Content-Length is absent.
    const reader = request.body?.getReader();
    if (!reader) return reply(400, { error: "Confirmation required" });
    const decoder = new TextDecoder();
    let payload = "";
    let length = 0;
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      length += value.length;
      if (length > 4096) {
        await reader.cancel();
        return reply(413, { error: "Request too large" });
      }
      payload += decoder.decode(value, { stream: true });
    }
    let input;
    try {
      input = JSON.parse(payload + decoder.decode());
    } catch {
      return reply(400, { error: "Invalid confirmation" });
    }
    if (
      input?.confirmation !== "DELETE" || typeof input.password !== "string" ||
      !input.password || input.password.length > 1024
    ) {
      return reply(400, {
        error: "Confirmation and current password required",
      });
    }
    const auth = createClient(url, publicKey, {
      ...authOptions,
      global: { fetch: fetcher },
    }).auth;
    const reauth = await auth.signInWithPassword({
      email: user.email,
      password: input.password,
    });
    if (reauth.error || reauth.data.user?.id !== user.id) {
      return reply(403, { error: "Could not verify the current password" });
    }
    // An account requiring MFA must use an AAL2 session for this action.
    const assurance = await auth.mfa.getAuthenticatorAssuranceLevel(token);
    if (
      assurance.error || (assurance.data.nextLevel === "aal2" &&
        assurance.data.currentLevel !== "aal2")
    ) {
      return reply(403, {
        error: "Verify your sign-in before deleting the account",
      });
    }
    const deletion = await admin.auth.admin.deleteUser(user.id);
    return deletion.error
      ? reply(500, { error: "Could not delete the account" })
      : reply(200, { deleted: true });
  } catch {
    return reply(500, { error: "Account service unavailable" });
  }
}
