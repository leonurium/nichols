# Promo Key Proxy

The free "Ultimate Bar Cloud" tier. Holds the upstream provider key **server-side** so nothing secret ships in the app (ADR-005), and gives every Mac a small daily allowance without an account.

**Status: deployed and live.**

```
https://ultimate-bar-proxy.lool.workers.dev
```

Gateway: Cloudflare Worker (`lool.workers.dev` subdomain). Upstream: 9Router, model
`eridian`, pinned. `Brand.cloudProxyURL` points at it, so the "Ultimate Bar Cloud"
option is enabled in Settings.

Production checks against the live URL:

| Check | Result |
| --- | --- |
| Valid reply | `200` with reply + `remaining` |
| Missing `x-device-id` | `400` |
| Wrong path | `404` |
| `GET` | `405` |
| Key or upstream host in body | **none** |
| Reliability, 8 sequential | **5/8** (2 malformed JSON, 1 error-as-content, 1 timeout) |

The reliability number is the real story: `eridian` is a routing combo and roughly
one request in three fails after retry. The app falls back to a scripted line, so the
pet never breaks — but a third of conversations degrade. See `docs/ROUTER.md`.

---

## Why this exists

An API key inside an app binary is recoverable with `strings` in under a minute. Shipping one is not an option. The proxy is the only way to offer a free tier without handing out a key.

## How the free tier works

1. On first use the app mints a random device id (32 hex chars from a UUID) and stores it in `UserDefaults`. It is not derived from hardware and identifies no person.
2. Every request carries it as `x-device-id`.
3. The proxy counts usage per device **and** per IP, per UTC day.
4. Over the limit → `429` with a `retry-after` header; the app shows "Free messages used up. Resets tomorrow."

Defaults: **40 messages/device/day**, **120 messages/IP/day**. Both are environment variables.

Two deliberate choices:

- **Failed upstream calls still consume quota.** Otherwise an abuser retries against a failing upstream forever at your cost.
- **A determined user can reset the device id** (Settings → "Reset free tier"). The per-IP cap is what actually bounds abuse. This is a real limitation, not an oversight — see below.

## API

`POST /v1/reply`

```http
x-device-id: <16–64 chars, [A-Za-z0-9_-]>
content-type: application/json

{
  "messages": [{ "role": "user", "content": "hello" }],
  "language": "en" | "id"
}
```

`200`

```json
{ "reply": "Purr. Hello there.", "remaining": { "device": 39, "ip": 119 } }
```

`429`

```json
{ "error": "daily limit reached", "limit": { "device": 40, "ip": 120 },
  "used": { "device": 41, "ip": 41 }, "resetsInSeconds": 23535 }
```

Errors are deliberately coarse: `400` bad request, `404` wrong path, `405` wrong method, `413` body too large, `429` quota, `502` upstream failure, `504` upstream timeout. **Upstream error bodies are never forwarded** — they can contain account details or key fragments.

## Security properties

| Property | How |
| --- | --- |
| Upstream key never leaves the server | Read from `env.UPSTREAM_API_KEY`; only `authorization` goes outbound |
| Client cannot rewrite the persona | System prompt is built server-side; `role: "system"` from clients is rejected |
| Not a general LLM gateway | Persona + 120-token cap + 500-char input cap + 12-message cap |
| No account, no PII | Random device id only; no email, no hardware identifiers |
| Bounded abuse | Per-device and per-IP daily quotas |
| No browser use | CORS header set to `null`; this is a native-client endpoint |

## Development

Zero dependencies. Node 26 strips TypeScript natively, so no build step and no `node_modules`.

```bash
cd proxy
npm test                          # 21 tests, no network
MOCK_UPSTREAM=1 node dev-server.ts   # local server on :8787, canned replies
```

Against a real provider:

```bash
UPSTREAM_API_KEY=gsk_... node dev-server.ts
```

## Deploying to Cloudflare

```bash
cd proxy
npx wrangler login
npx wrangler kv namespace create QUOTA      # paste the id into wrangler.toml
npx wrangler secret put UPSTREAM_API_KEY    # never put the key in wrangler.toml
npx wrangler deploy
```

Then point the app at it:

```swift
// Sources/NicholsKernel/Brand.swift
public static let cloudProxyURL: URL? = URL(string: "https://ultimate-bar-proxy.<account>.workers.dev")
```

`cloudProxyURL` is `nil` by default, which hides the cloud option in Settings entirely rather than offering something that cannot work.

## Choosing the upstream model

`UPSTREAM_MODEL` and `UPSTREAM_BASE_URL` are variables, so switching providers is a config change, not a client release. At 40 messages/device/day and short replies, cost is dominated by prompt tokens.

| Provider | Notes |
| --- | --- |
| Groq | Cheapest and fastest, generous free tier. |
| OpenAI `gpt-4o-mini` | Slightly slower, comparable cost, very predictable quality. |
| Anthropic Haiku | Best persona voice; highest per-message cost. |
| Custom router (9Router) | Works, with caveats. See [ROUTER.md](ROUTER.md). |

Any OpenAI-compatible endpoint works. If it routes to reasoning models, read
[ROUTER.md](ROUTER.md) first — the token budget and error filtering there are not
optional.

## Known limitations

- **Device quota is resettable by the user.** Unavoidable without accounts; the IP cap is the real bound.
- **IP quotas punish shared NAT.** Everyone behind one office or campus network shares 120 messages/day. Raise `IP_DAILY_LIMIT` if that becomes a support issue.
- **No spend ceiling per day.** If the IP cap is set too high, a distributed abuser could run up a bill. Set a Cloudflare budget alert before launch.
- **Deployed, not load-tested.** Live at `https://ultimate-bar-proxy.lool.workers.dev`. Only single-request traffic has been exercised; no concurrency or sustained-load test has been run.
