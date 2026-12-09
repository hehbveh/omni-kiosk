import { json } from "../../../lib/util.js";

export async function onRequestPost({ request, env }) {
  const body = await request.json().catch(() => null);
  if (!body || !body.device_id || !Number.isInteger(body.command_id)) return json({ error: "bad request" }, 400);
  const now = Date.now();
  const cmd = await env.DB.prepare(`SELECT type FROM commands WHERE id = ?1 AND device_id = ?2`)
    .bind(body.command_id, body.device_id).first();
  if (!cmd) return json({ error: "unknown command" }, 404);

  // never keep Wi-Fi passwords around once the tablet has them
  const scrub = cmd.type === "wifi" ? `, payload = '{"scrubbed":true}'` : "";
  await env.DB.prepare(
    `UPDATE commands SET state = ?1, result = ?2, done_at = ?3 ${scrub} WHERE id = ?4`
  ).bind(body.ok ? "done" : "failed", String(body.message || "").slice(0, 2000), now, body.command_id).run();

  if (typeof body.screenshot === "string" && body.screenshot.length < 1_500_000) {
    await env.DB.prepare(`UPDATE devices SET screenshot = ?1, screenshot_at = ?2 WHERE id = ?3`)
      .bind(body.screenshot, now, body.device_id).run();
  }
  return json({ ok: true });
}
