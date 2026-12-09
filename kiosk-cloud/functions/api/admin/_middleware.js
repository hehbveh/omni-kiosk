import { json, safeEqual } from "../../../lib/util.js";

// Brute-force guard: 10 wrong passwords from one IP locks that IP out for 15 minutes.
const MAX_FAILS = 10;
const WINDOW_MS = 15 * 60 * 1000;

export async function onRequest(ctx) {
  const { request, env } = ctx;
  const ip = request.headers.get("cf-connecting-ip") || "unknown";
  const now = Date.now();

  const row = await env.DB.prepare(`SELECT count, window_start FROM auth_fails WHERE ip = ?1`).bind(ip).first();
  const active = row && now - row.window_start < WINDOW_MS;
  if (active && row.count >= MAX_FAILS) {
    const mins = Math.ceil((row.window_start + WINDOW_MS - now) / 60000);
    return json({ error: `too many wrong passwords, try again in ${mins} min` }, 429);
  }

  const auth = request.headers.get("authorization") || "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  if (!env.ADMIN_TOKEN || !safeEqual(token, env.ADMIN_TOKEN)) {
    // an empty password is not a guess, so it doesn't count toward the lockout
    if (!token) return json({ error: "unauthorized" }, 401);
    await env.DB.prepare(
      `INSERT INTO auth_fails (ip, count, window_start) VALUES (?1, 1, ?2)
       ON CONFLICT(ip) DO UPDATE SET
         count = CASE WHEN ?2 - window_start < ?3 THEN count + 1 ELSE 1 END,
         window_start = CASE WHEN ?2 - window_start < ?3 THEN window_start ELSE ?2 END`
    ).bind(ip, now, WINDOW_MS).run();
    return json({ error: "unauthorized" }, 401);
  }
  return ctx.next();
}
