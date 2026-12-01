# Ultimate Bar proxy

Free-tier gateway for Ultimate Bar. See [../docs/PROMO_PROXY.md](../docs/PROMO_PROXY.md).

```bash
npm test                            # 21 tests, offline
MOCK_UPSTREAM=1 node dev-server.ts  # local :8787
npx wrangler deploy                 # after configuring wrangler.toml
```

The upstream API key is a Workers secret (`wrangler secret put UPSTREAM_API_KEY`) and is never committed.
