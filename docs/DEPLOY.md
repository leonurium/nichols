# Deploying the Worker — Step by Step

Takes about 15 minutes. No prior Cloudflare experience assumed.

Two account prerequisites: a **Cloudflare account** (free) and your **9Router API
key** (rotate the one used during development first — it was pasted into a chat).

---

## Step 0 — Rotate the router key

The key used during development is compromised. In the 9Router dashboard, revoke it
and create a new one. Keep it somewhere safe for step 4; it is never written to a file.

---

## Step 1 — Install and log in to wrangler

`wrangler` is Cloudflare's CLI. There is no global install, so `npx` runs it.

```bash
cd proxy
npx wrangler login
```

This opens a browser. Approve the request, then confirm:

```bash
npx wrangler whoami
```

You should see your account email and an account id. If it says "not authenticated",
run `npx wrangler login` again.

---

## Step 2 — Create the KV namespace for quotas

Quota counters need persistent storage. Cloudflare KV is the cheap option.

```bash
npx wrangler kv namespace create QUOTA
```

It prints something like:

```
[[kv_namespaces]]
binding = "QUOTA"
id = "a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6"
```

Copy that `id`. Then create the preview namespace, used by `wrangler dev`:

```bash
npx wrangler kv namespace create QUOTA --preview
```

Copy its `id` too.

---

## Step 3 — Paste both ids into `wrangler.toml`

Open `proxy/wrangler.toml` and replace the two placeholders:

```toml
[[kv_namespaces]]
binding = "QUOTA"
id = "a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6"          # from step 2, first command
preview_id = "f6e5d4c3b2a1f0e9d8c7b6a5f4e3d2c1"  # from step 2, --preview
```

Verify it parses:

```bash
npx wrangler deploy --dry-run
```

Expect a summary ending in `--dry-run: exiting now.` with no errors.

---

## Step 4 — Store the API key as a secret

Never put the key in `wrangler.toml` — that file is committed to git.

```bash
npx wrangler secret put UPSTREAM_API_KEY
```

It prompts `Enter a secret value:` — paste the **new** 9Router key and press Enter.
The value is not echoed and is not retrievable afterwards.

Confirm it exists (this lists names only, never values):

```bash
npx wrangler secret list
```

Expect `UPSTREAM_API_KEY`. If you also see `UPSTREAM_BASE_URL` or `UPSTREAM_MODEL`,
delete those — they belong in `[vars]`, not secrets.

---

## Step 5 — Confirm the model settings

`wrangler.toml` should already contain:

```toml
[vars]
UPSTREAM_BASE_URL = "https://entitled-indira-leonurium-13070948.koyeb.app/v1"
UPSTREAM_MODEL = "eridian"
DEVICE_DAILY_LIMIT = "40"
IP_DAILY_LIMIT = "120"
```

`eridian` is pinned deliberately. See `docs/ROUTER.md` for why, and for the
measured reliability (~75% through the proxy).

---

## Step 6 — Test locally against the real worker runtime

Before deploying, run it in Cloudflare's local simulator. This uses the real
`workerd` runtime and your real KV binding, so it catches problems the Node dev
server cannot.

```bash
npx wrangler dev
```

In another terminal:

```bash
curl -s -X POST localhost:8787/v1/reply \
  -H 'x-device-id: abcdefghijklmnop1234' \
  -H 'content-type: application/json' \
  -d '{"messages":[{"role":"user","content":"hello"}],"language":"en"}'
```

Expect a JSON body with `reply` and `remaining`. If you get
`{"error":"upstream ..."}`, the key or model is wrong — check step 4 and 5.

Press `Ctrl-C` when satisfied.

---

## Step 7 — Deploy

```bash
npx wrangler deploy
```

Output ends with a URL:

```
Deployed ultimate-bar-proxy triggers
  https://ultimate-bar-proxy.<your-subdomain>.workers.dev
```

That URL is your `Brand.cloudProxyURL`.

---

## Step 8 — Verify the deployed Worker

Replace `<URL>` with the one from step 7.

```bash
# 1. Basic reply
curl -s -X POST <URL>/v1/reply \
  -H 'x-device-id: abcdefghijklmnop1234' \
  -H 'content-type: application/json' \
  -d '{"messages":[{"role":"user","content":"hello"}],"language":"en"}'

# 2. Missing device id must be rejected
curl -s -o /dev/null -w '%{http_code}\n' -X POST <URL>/v1/reply \
  -H 'content-type: application/json' -d '{"messages":[{"role":"user","content":"hi"}]}'
# expect 400

# 3. Wrong path
curl -s -o /dev/null -w '%{http_code}\n' -X POST <URL>/admin -H 'x-device-id: abcdefghijklmnop1234'
# expect 404
```

Then confirm the key is not exposed anywhere:

```bash
curl -s -X POST <URL>/v1/reply -H 'x-device-id: abcdefghijklmnop1234' \
  -H 'content-type: application/json' \
  -d '{"messages":[{"role":"user","content":"hi"}]}' | grep -i "sk-" && echo "LEAK" || echo "no key in response"
```

---

## Step 9 — Put the URL into the app

Edit `Sources/NicholsKernel/Brand.swift`:

```swift
public static let cloudProxyURL: URL? = URL(string: "https://ultimate-bar-proxy.<your-subdomain>.workers.dev")
```

That single change makes the "Ultimate Bar Cloud" option appear in Settings. While
it is `nil`, the option is hidden — by design, so the app never offers something
that cannot work.

Then rebuild and sign:

```bash
make release
```

---

## Step 10 — Protect your spend

Do this before the URL is public. You are paying for every message, and
`eridian` routes to free providers but the 9Router host is yours.

1. **Cloudflare dashboard → Workers & Pages → ultimate-bar-proxy → Metrics.** Watch
   request volume for the first day.
2. **Set a billing alert** at Cloudflare → Billing → Notifications, so you are
   emailed if usage spikes.
3. **Check your 9Router / Koyeb bill.** The Worker is cheap; the upstream is the
   real cost, and a distributed abuser can run it up.

Tighten `IP_DAILY_LIMIT` (currently 120) if you see abuse — it is a one-line
`wrangler.toml` change plus `npx wrangler deploy`.

---

## Updating later

```bash
cd proxy
npx wrangler deploy
```

Changing caps or the model: edit `wrangler.toml`, then `npx wrangler deploy`.
Changing the key: `npx wrangler secret put UPSTREAM_API_KEY`, no redeploy needed.

---

## Rolling back

```bash
npx wrangler deployments list
npx wrangler rollback [deployment-id]
```

---

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `You are not authenticated` | not logged in | `npx wrangler login` |
| `KV namespace not found` | wrong id in `wrangler.toml` | re-run step 2, paste both ids |
| `UPSTREAM_API_KEY is not defined` | secret not set | `npx wrangler secret put UPSTREAM_API_KEY` |
| `502 upstream returned an error as content` | 9Router routed to a broken provider | expected sometimes; the app falls back to a scripted line |
| `504 upstream timeout` | slow provider pick | expected sometimes; see `docs/ROUTER.md` |
| Cloud option missing in Settings | `cloudProxyURL` still `nil` | step 9 |
| `429` immediately | daily cap already hit by testing | raise caps, or wait for UTC midnight |

## Notes

- The Worker is stateless; all state is KV. Deleting the namespaces resets every
  device's quota.
- `wrangler.toml` is committed; secrets are not. Never add the key to it.
- Logs: `npx wrangler tail` streams live requests. Useful during rollout, but it
  shows request bodies — do not leave it running unattended.
