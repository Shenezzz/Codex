import { createClient } from "npm:@supabase/supabase-js@2.95.3";
import { parseFix, starter, validateWalk } from "./validation.ts";

const limit = 256 * 1024;
const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const resolution = Number(Deno.env.get("EXPLORATION_RESOLUTION") ?? "11");
const reply = (status: number, data: unknown) =>
  Response.json(data, {
    status,
    headers: { "Cache-Control": "no-store" },
  });

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return reply(405, { error: "Method not allowed" });
  }
  const jwt = request.headers.get("Authorization")?.match(/^Bearer (\S+)$/i)
    ?.[1];
  if (!jwt) return reply(401, { error: "Sign in required" });
  try {
    const db = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      {
        auth: { persistSession: false, autoRefreshToken: false },
      },
    );
    const { data: { user }, error: authError } = await db.auth.getUser(jwt);
    if (authError || !user) return reply(401, { error: "Sign in required" });
    if (!Number.isInteger(resolution) || resolution < 9 || resolution > 13) {
      return reply(500, { error: "Invalid server configuration" });
    }
    if (Number(request.headers.get("content-length") ?? 0) > limit) {
      return reply(413, { error: "Walk too large" });
    }
    const reader = request.body?.getReader();
    if (!reader) return reply(400, { error: "Missing request body" });
    const bytes = new Uint8Array(limit);
    let size = 0;
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      if (size + value.length > limit) {
        await reader.cancel();
        return reply(413, { error: "Walk too large" });
      }
      bytes.set(value, size);
      size += value.length;
    }
    let input;
    try {
      input = JSON.parse(new TextDecoder().decode(bytes.subarray(0, size)));
    } catch {
      return reply(400, { error: "Invalid JSON" });
    }
    const now = Date.now();
    if (input?.action === "initialize") {
      const fix = parseFix(input.fix);
      if (!fix || fix[3] > now + 5000 || fix[3] < now - 7 * 86400000) {
        return reply(400, { error: "Invalid starter fix" });
      }
      const area = starter(fix, resolution);
      const { error } = await db.rpc("initialize_exploration", {
        player: user.id,
        grid_resolution: resolution,
        local_cells: area.local,
        starter_cells: area.starter,
      });
      return error
        ? reply(500, { error: "Could not save starter region" })
        : reply(200, { initialized: true });
    }
    if (
      input?.action !== "submit" || typeof input.id !== "string" ||
      !uuid.test(input.id)
    ) {
      return reply(400, { error: "Invalid activity" });
    }
    const hash = await crypto.subtle.digest(
      "SHA-256",
      new TextEncoder().encode(JSON.stringify(input.segments ?? null)),
    );
    const fingerprint = Array.from(
      new Uint8Array(hash),
      (byte) => byte.toString(16).padStart(2, "0"),
    ).join("");
    const prior = await db.from("activities").select(
      "user_id,submission_hash,exploration_result",
    )
      .eq("id", input.id).maybeSingle();
    if (prior.error) return reply(500, { error: "Could not check activity" });
    if (prior.data) {
      return prior.data.user_id === user.id &&
          prior.data.submission_hash === fingerprint
        ? reply(200, prior.data.exploration_result)
        : reply(409, { error: "Activity already exists" });
    }
    const region = await db.from("exploration_regions").select("resolution").eq(
      "user_id",
      user.id,
    ).maybeSingle();
    if (region.error) {
      return reply(500, { error: "Could not load starter region" });
    }
    if (!region.data) return reply(409, { error: "Starter region required" });
    const walk = validateWalk(input.segments, now, region.data.resolution);
    if (!walk) return reply(400, { error: "Invalid or expired walk" });
    const { data, error } = await db.rpc("commit_exploration", {
      player: user.id,
      activity: input.id,
      fingerprint,
      started: walk.started,
      ended: walk.ended,
      distance_m: walk.distance,
      discoveries: walk.cells,
      walk_active_ms: walk.activeMs,
    });
    if (error) {
      const status = error.code === "PT409"
        ? 409
        : error.code === "PT429"
        ? 429
        : 500;
      return reply(status, {
        error: status === 500 ? "Could not save walk" : error.message,
      });
    }
    return reply(200, data);
  } catch {
    return reply(500, { error: "Exploration service unavailable" });
  }
});
