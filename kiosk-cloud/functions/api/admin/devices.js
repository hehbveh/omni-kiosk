import { json } from "../../../lib/util.js";

export async function onRequestGet({ env }) {
  const { results: devices } = await env.DB.prepare(
    `SELECT id, name, status, last_seen, screenshot_at FROM devices ORDER BY name`
  ).all();
  const { results: cmds } = await env.DB.prepare(
    `SELECT id, device_id, type, payload, state, result, created_at, done_at FROM commands
     ORDER BY id DESC LIMIT 100`
  ).all();
  return json({
    now: Date.now(),
    devices: devices.map((d) => ({
      ...d,
      status: JSON.parse(d.status || "{}"),
      commands: cmds.filter((c) => c.device_id === d.id).slice(0, 12).map((c) => {
        const p = JSON.parse(c.payload || "{}");
        if (c.type === "wifi") delete p.password;
        return { ...c, payload: p };
      }),
    })),
  });
}
