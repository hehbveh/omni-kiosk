export async function onRequestGet({ request, env }) {
  const id = new URL(request.url).searchParams.get("id");
  const row = await env.DB.prepare(`SELECT screenshot FROM devices WHERE id = ?1`).bind(id).first();
  if (!row || !row.screenshot) return new Response("none", { status: 404 });
  const bytes = Uint8Array.from(atob(row.screenshot), (c) => c.charCodeAt(0));
  return new Response(bytes, { headers: { "content-type": "image/jpeg", "cache-control": "no-store" } });
}
