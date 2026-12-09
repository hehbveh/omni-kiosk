import { json } from "../../../lib/util.js";

const RESEND_AFTER_MS = 120_000;

export async function onRequestPost({ request, env }) {
  const body = await request.json().catch(() => null);
  if (!body || typeof body.id !== "string" || !body.id) return json({ error: "bad request" }, 400);
  const now = Date.now();
  const status = JSON.stringify(body.status || {}).slice(0, 20_000);

  await env.DB.prepare(
    `INSERT INTO devices (id, name, status, last_seen) VALUES (?1, ?2, ?3, ?4)
     ON CONFLICT(id) DO UPDATE SET name = ?2, status = ?3, last_seen = ?4`
  ).bind(body.id, String(body.name || body.id).slice(0, 80), status, now).run();

  const { results } = await env.DB.prepare(
    `SELECT id, type, payload FROM commands
     WHERE device_id = ?1 AND (state = 'queued' OR (state = 'sent' AND sent_at < ?2))
     ORDER BY id LIMIT 10`
  ).bind(body.id, now - RESEND_AFTER_MS).all();

  if (results.length) {
    const ids = results.map((r) => r.id);
    await env.DB.prepare(
      `UPDATE commands SET state = 'sent', sent_at = ?1 WHERE id IN (${ids.map(() => "?").join(",")})`
    ).bind(now, ...ids).run();
  }

  return json({
    commands: results.map((r) => ({ id: r.id, type: r.type, payload: JSON.parse(r.payload || "{}") })),
    poll_ms: 15_000,
  });
}
