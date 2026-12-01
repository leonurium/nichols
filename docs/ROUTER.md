# Connecting a Custom Router (9Router)

The proxy speaks the OpenAI chat-completions shape, so any compatible router can
back the free tier. This documents the 9Router setup and, importantly, the two
failure modes it exposed.

## Configuration

`proxy/wrangler.toml`:

```toml
[vars]
UPSTREAM_BASE_URL = "https://<your-router-host>/v1"
UPSTREAM_MODEL = "eridian"
```

Then set the key as a secret (never in the file):

```bash
cd proxy
npx wrangler secret put UPSTREAM_API_KEY
```

Locally, without wrangler:

```bash
cd proxy
UPSTREAM_BASE_URL="https://<host>/v1" \
UPSTREAM_API_KEY="sk-..." \
UPSTREAM_MODEL="eridian" \
node dev-server.ts
```

## Verify before trusting it

`probe.sh` answers the only question that matters: does this model produce a
non-streaming reply, quickly, without a reasoning preamble?

```bash
cd proxy
BASE_URL="https://<host>/v1" API_KEY="sk-..." MODEL=eridian RUNS=5 ./probe.sh
```

A provider can return HTTP 200 and still be unusable for a Touch Bar bubble. The
probe checks for the specific failure shapes below.

## Finding 1 — reasoning models need a much larger token budget

**Symptom.** HTTP 200, valid JSON, `choices[0].message.content: null`,
`finish_reason: "length"`.

**Cause.** The combo routed to a reasoning model that spent the entire
`max_tokens` budget on hidden reasoning and had nothing left for content. A
120-token cap (the original value) is far too small.

**Measured** against `eridian` with identical prompts:

| `max_tokens` | Success |
| --- | --- |
| 120 | intermittent, frequently `null` content |
| 1000 | **10/10** |

The proxy now sends 1000. The *reply* is still capped by the persona prompt, so
this does not make replies longer — it only stops reasoning from eating the budget.

## Finding 2 — some providers return errors as content in a 200 body

**Symptom.** The app displayed `[CommandCode error: {"type":"server_error",...}]`
as if the pet had said it. It also appeared once as an Antigravity "no longer
supported" notice.

**Cause.** An upstream returned HTTP 200 with provider error text in the content
field. Passing content through unchanged meant raw provider errors reached the user.

**Fix.** `looksLikeUpstreamError()` rejects bracket-prefixed error text and known
provider messages, treating the attempt as failed, then retrying once. Covered by
tests, including a false-positive check that `"[happy] *stretches* hello!"` still
passes through.

## Measured reliability of `eridian`

Direct to 9Router, no proxy: **10/10 succeeded**, latency median ~4s, max 16.5s.
The upstream itself is healthy.

Through the full proxy, 12 requests:

| Outcome | Count |
| --- | --- |
| `200` with a real pet reply | **9** |
| `502` upstream returned an error as content | 2 |
| `502` upstream returned malformed JSON | 1 |
| provider errors leaked to the user | **0** |

**75% success.** The three failures are all the combo routing to a provider that
misbehaves; a retry does not help when consecutive picks do the same.

## Finding 3 — some providers return malformed JSON

Observed intermittently: a `200` response whose body is not valid JSON
(`Invalid control character at ...`). The pet never sees this — the proxy now
detects it, retries once, and reports `502 upstream returned malformed JSON`.

## Finding 4 — every exception was reported as a timeout

The original `catch` block labelled *all* transport exceptions as
`upstream timeout`, which made the first round of diagnosis actively misleading: a
fast 4s failure was reported as a 60s timeout. Errors are now classified:

| Cause | Status |
| --- | --- |
| `AbortError` / `TimeoutError` | `504 upstream timeout` |
| anything else thrown by `fetch` | `502 upstream connection failed` |
| body is not JSON | `502 upstream returned malformed JSON` |

## Timeout budget

The ordering now matters and is asserted by a test:

| Layer | Budget |
| --- | --- |
| Client (`CloudBrain`) | 30s |
| Proxy total, including retry | 25s |
| Single upstream attempt | 15s |

The client must outlast the proxy, otherwise it gives up while the proxy keeps
working — paying for replies nobody receives. An earlier version had the client at
20s and the proxy at 60s, which was backwards.

## Is it suitable?

**Yes for a beta, with caveats.** The client already degrades to a scripted line
when the cloud fails, so the pet still responds. But:

- ~30% of requests fail after retry, which is high for a paid-feeling product.
- A `504` means the user waits up to 60s for a fallback. 60s is too long for a pet.
- `eridian` is a routing combo across free providers, so quality and latency vary
  request to request. That variance is the tradeoff for the cost.

**Recommendations, in order:**

1. **Use a single pinned model** rather than a combo. `astrophage` and
   `openrouter/openrouter/free` were more predictable when they answered; the
   variance in the combo comes from routing.
2. ~~**Lower the upstream timeout to ~20s**~~ — **done.** Single attempt 15 s,
   total budget including retry 25 s, client patience 30 s. The client must outlast
   the proxy, which is asserted by a test.
3. **Keep the retry.** It converts empty-content failures into successes cheaply.

## Rotating the key

The key used during this investigation was pasted into a chat transcript and must
be considered compromised. Rotate it in the 9Router dashboard, then:

```bash
npx wrangler secret put UPSTREAM_API_KEY
```

No client change or rebuild is required — the key lives only on the server.
