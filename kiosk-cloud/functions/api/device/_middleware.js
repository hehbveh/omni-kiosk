import { json, safeEqual } from "../../../lib/util.js";

export async function onRequest(ctx) {
  const token = ctx.request.headers.get("x-device-token");
  if (!ctx.env.DEVICE_TOKEN || !safeEqual(token, ctx.env.DEVICE_TOKEN)) {
    return json({ error: "unauthorized" }, 401);
  }
  return ctx.next();
}
