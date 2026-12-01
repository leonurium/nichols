/**
 * Local dev server. Runs the exact same handler the Worker runs, on plain Node,
 * so the service can be exercised without wrangler or a Cloudflare account.
 *
 *   UPSTREAM_API_KEY=gsk_... node dev-server.ts
 *   curl -s localhost:8787/v1/reply -H 'x-device-id: abcdefghijklmnop' \
 *        -H 'content-type: application/json' \
 *        -d '{"messages":[{"role":"user","content":"hi"}]}'
 *
 * Set MOCK_UPSTREAM=1 to skip the network and return a canned reply.
 */
import { createServer } from "node:http";
import { handleRequest, type Env, type KV } from "./src/index.ts";

class MemoryKV implements KV {
  private store = new Map<string, { value: string; expiresAt?: number }>();

  async get(key: string): Promise<string | null> {
    const entry = this.store.get(key);
    if (!entry) return null;
    if (entry.expiresAt && Date.now() / 1000 > entry.expiresAt) {
      this.store.delete(key);
      return null;
    }
    return entry.value;
  }

  async put(key: string, value: string, options?: { expirationTtl?: number }): Promise<void> {
    this.store.set(key, {
      value,
      expiresAt: options?.expirationTtl ? Date.now() / 1000 + options.expirationTtl : undefined,
    });
  }
}

const env: Env = {
  UPSTREAM_BASE_URL: process.env.UPSTREAM_BASE_URL ?? "https://api.groq.com/openai/v1",
  UPSTREAM_API_KEY: process.env.UPSTREAM_API_KEY ?? "",
  UPSTREAM_MODEL: process.env.UPSTREAM_MODEL ?? "llama-3.3-70b-versatile",
  QUOTA: new MemoryKV(),
  DEVICE_DAILY_LIMIT: process.env.DEVICE_DAILY_LIMIT ?? "40",
  IP_DAILY_LIMIT: process.env.IP_DAILY_LIMIT ?? "120",
};

const mockFetch = (async () =>
  new Response(JSON.stringify({ choices: [{ message: { content: "Purr. Hello there." } }] }), {
    status: 200,
  })) as unknown as typeof fetch;

const fetchImpl = process.env.MOCK_UPSTREAM === "1" ? mockFetch : fetch;

const port = Number(process.env.PORT ?? 8787);

if (!env.UPSTREAM_API_KEY && process.env.MOCK_UPSTREAM !== "1") {
  console.warn("UPSTREAM_API_KEY is empty; requests will fail upstream. Set MOCK_UPSTREAM=1 to test offline.");
}

createServer(async (req, res) => {
  const chunks: Buffer[] = [];
  for await (const chunk of req) chunks.push(chunk as Buffer);

  const headers = new Headers();
  for (const [key, value] of Object.entries(req.headers)) {
    if (typeof value === "string") headers.set(key, value);
  }
  // Simulate Cloudflare's client-IP header so quota behaves the same locally.
  if (!headers.has("cf-connecting-ip")) headers.set("cf-connecting-ip", "127.0.0.1");

  const request = new Request(`http://localhost:${port}${req.url}`, {
    method: req.method,
    headers,
    body: req.method === "GET" || req.method === "HEAD" ? undefined : Buffer.concat(chunks),
  });

  const response = await handleRequest(request, env, new Date(), fetchImpl);
  res.writeHead(response.status, Object.fromEntries(response.headers));
  res.end(await response.text());
}).listen(port, () => {
  console.log(`proxy listening on http://localhost:${port} (mock=${process.env.MOCK_UPSTREAM === "1"})`);
});
