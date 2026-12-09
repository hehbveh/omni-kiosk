export const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });

/** Constant-time string compare so tokens can't be guessed by timing. */
export function safeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string") return false;
  const ea = new TextEncoder().encode(a);
  const eb = new TextEncoder().encode(b);
  if (ea.length !== eb.length) return false;
  let diff = 0;
  for (let i = 0; i < ea.length; i++) diff |= ea[i] ^ eb[i];
  return diff === 0;
}

export const COMMANDS = {
  ping: () => ({}),
  reload: () => ({}),
  clear_cache: () => ({}),
  screenshot: () => ({}),
  reboot: () => ({}),
  set_url: (p) => {
    const u = new URL(String(p.url || ""));
    if (u.protocol !== "https:") throw new Error("URL must start with https://");
    return { url: u.toString() };
  },
  brightness: (p) => {
    const level = Math.round(Number(p.level));
    if (!(level >= 1 && level <= 255)) throw new Error("brightness must be 1-255");
    return { level };
  },
  wifi: (p) => {
    const ssid = String(p.ssid || "").trim();
    const password = String(p.password || "");
    if (!ssid) throw new Error("ssid required");
    if (password && password.length < 8) throw new Error("WPA password must be 8+ characters");
    return { ssid, password };
  },
  update: (p) => {
    const u = new URL(String(p.url || ""));
    if (u.protocol !== "https:") throw new Error("APK URL must be https://");
    return { url: u.toString() };
  },
};
