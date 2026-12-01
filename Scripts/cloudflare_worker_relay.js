/**
 * KIWI Secure Non-LAN Cloudflare Worker Relay (Hardened Self-Hosted HTTPS Relay)
 * ==============================================================================
 * Bind a KV namespace named `KIWI_KV` and secret `KIWI_AUTH_TOKEN` in Cloudflare Workers:
 *   - Desktop bridge pushes via: PUT https://your-worker.workers.dev/api/v1/quota
 *   - iPhone KIWI app & widgets pull via: GET https://your-worker.workers.dev/api/v1/quota
 *
 * Security Hardening:
 *   1. Strict pathname check: ONLY `/api/v1/quota` is served (other paths return 404).
 *   2. Constant-time Bearer token verification using SHA-256 digest comparison
 *      (eliminates length & early-exit timing side channels).
 *   3. Exact UTF-8 byte length validation via TextEncoder (<= 65536 bytes).
 *   4. Strict JSON parsing & schema validation before persisting to KV.
 */

const ALLOWED_PATH = "/api/v1/quota";
const MAX_PAYLOAD_BYTES = 65536;
const JSON_HEADERS = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store"
};

async function timingSafeEqualStrings(a, b) {
  const enc = new TextEncoder();
  const [hashA, hashB] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b))
  ]);
  const bytesA = new Uint8Array(hashA);
  const bytesB = new Uint8Array(hashB);
  let diff = 0;
  for (let i = 0; i < bytesA.length; i++) {
    diff |= bytesA[i] ^ bytesB[i];
  }
  return diff === 0;
}

function isValidQuotaPayload(parsed) {
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return false;
  }
  if (parsed.encrypted === true) {
    return (
      typeof parsed.alg === "string" &&
      typeof parsed.salt === "string" &&
      typeof parsed.nonce === "string" &&
      typeof parsed.ciphertext === "string" &&
      typeof parsed.tag === "string"
    );
  }
  return Array.isArray(parsed.accounts);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname !== ALLOWED_PATH) {
      return new Response(JSON.stringify({ error: "Not Found" }), {
        status: 404,
        headers: JSON_HEADERS
      });
    }

    const secret = typeof env.KIWI_AUTH_TOKEN === "string" ? env.KIWI_AUTH_TOKEN.trim() : "";
    const authHeader = request.headers.get("Authorization") || "";
    const expectedHeader = `Bearer ${secret}`;
    const authorized = secret.length > 0 && (await timingSafeEqualStrings(authHeader, expectedHeader));
    if (!authorized) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: JSON_HEADERS
      });
    }

    if (request.method === "PUT" || request.method === "POST") {
      const body = await request.text();
      const byteLength = new TextEncoder().encode(body).byteLength;
      if (byteLength === 0 || byteLength > MAX_PAYLOAD_BYTES) {
        return new Response(JSON.stringify({ error: byteLength > MAX_PAYLOAD_BYTES ? "Payload too large" : "Empty payload" }), {
          status: byteLength > MAX_PAYLOAD_BYTES ? 413 : 400,
          headers: JSON_HEADERS
        });
      }

      let parsed;
      try {
        parsed = JSON.parse(body);
      } catch {
        return new Response(JSON.stringify({ error: "Invalid JSON payload" }), {
          status: 400,
          headers: JSON_HEADERS
        });
      }

      if (!isValidQuotaPayload(parsed)) {
        return new Response(JSON.stringify({ error: "Unsupported quota payload schema" }), {
          status: 400,
          headers: JSON_HEADERS
        });
      }

      await env.KIWI_KV.put("latest_quota", JSON.stringify(parsed), { expirationTtl: 86400 });
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: JSON_HEADERS
      });
    }

    if (request.method === "GET") {
      const stored = await env.KIWI_KV.get("latest_quota");
      if (!stored) {
        return new Response(JSON.stringify({ accounts: [] }), {
          status: 200,
          headers: JSON_HEADERS
        });
      }
      return new Response(stored, {
        status: 200,
        headers: JSON_HEADERS
      });
    }

    return new Response(JSON.stringify({ error: "Method Not Allowed" }), {
      status: 405,
      headers: JSON_HEADERS
    });
  }
};
