/**
 * KIWI Secure Non-LAN Cloudflare Worker Relay (Optional Self-Hosted HTTPS Relay)
 * ==============================================================================
 * Bind a KV namespace named `KIWI_KV` and secret `KIWI_AUTH_TOKEN` in Cloudflare Workers:
 *   - Desktop bridge pushes via: PUT https://your-worker.workers.dev/api/v1/quota
 *   - iPhone KIWI app & widgets pull via: GET https://your-worker.workers.dev/api/v1/quota
 * Both sides authenticate with `Authorization: Bearer <KIWI_AUTH_TOKEN>` and can
 * optionally wrap the body in AES-256-GCM (`--e2e-key`) so even Cloudflare only stores ciphertext.
 */
export default {
  async fetch(request, env) {
    const auth = request.headers.get("Authorization") || "";
    const expected = `Bearer ${env.KIWI_AUTH_TOKEN || ""}`;
    if (!env.KIWI_AUTH_TOKEN || auth !== expected) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { "Content-Type": "application/json" }
      });
    }

    if (request.method === "PUT" || request.method === "POST") {
      const body = await request.text();
      if (body.length > 65536) {
        return new Response("Payload too large", { status: 413 });
      }
      await env.KIWI_KV.put("latest_quota", body, { expirationTtl: 86400 });
      return new Response(JSON.stringify({ ok: true }), {
        headers: { "Content-Type": "application/json" }
      });
    }

    if (request.method === "GET") {
      const stored = await env.KIWI_KV.get("latest_quota");
      if (!stored) {
        return new Response(JSON.stringify({ accounts: [] }), {
          headers: { "Content-Type": "application/json", "Cache-Control": "no-store" }
        });
      }
      return new Response(stored, {
        headers: { "Content-Type": "application/json", "Cache-Control": "no-store" }
      });
    }

    return new Response("Method Not Allowed", { status: 405 });
  }
};
