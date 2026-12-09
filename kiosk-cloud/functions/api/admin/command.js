import { json, COMMANDS } from "../../../lib/util.js";

export async function onRequestPost({ request, env }) {
  const body = await request.json().catch(() => null);
  if (!body || !body.device_id || !COMMANDS[body.type]) return json({ error: "unknown command" }, 400);
  let payload;
  try {
    payload = COMMANDS[body.type](body.payload || {});
  } catch (e) {
    return json({ error: e.message }, 400);
  }
  const dev = await env.DB.prepare(`SELECT id FROM devices WHERE id = ?1`).bind(body.device_id).first();
  if (!dev) return json({ error: "unknown device" }, 404);
  const r = await env.DB.prepare(
    `INSERT INTO commands (device_id, type, payload, created_at) VALUES (?1, ?2, ?3, ?4)`
  ).bind(body.device_id, body.type, JSON.stringify(payload), Date.now()).run();
  return json({ ok: true, id: r.meta.last_row_id });
}
