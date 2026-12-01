#!/usr/bin/env bash
# Verifies the 9Router (or any OpenAI-compatible) endpoint is usable by the pet.
#
# The pet needs non-streaming replies within a few seconds and no reasoning
# preamble. This probe measures exactly that, because a provider can answer
# "200 OK" and still be unusable for a Touch Bar bubble.
#
#   BASE_URL=... API_KEY=... MODEL=eridian ./probe.sh
#
set -uo pipefail

BASE_URL="${BASE_URL:?set BASE_URL}"
API_KEY="${API_KEY:?set API_KEY}"
MODEL="${MODEL:-eridian}"
RUNS="${RUNS:-3}"
TIMEOUT="${TIMEOUT:-120}"

SYSTEM="You are a small pet on a MacBook Touch Bar. Reply in at most 2 short sentences, under 140 characters. Never mention being an AI."

echo "endpoint : $BASE_URL"
echo "model    : $MODEL"
echo "runs     : $RUNS"
echo

# 1. Model must be listed.
echo "--- model listing"
if curl -sf -m 30 -H "authorization: Bearer $API_KEY" "$BASE_URL/v1/models" \
   | grep -q "\"$MODEL\""; then
  echo "ok    $MODEL is advertised"
else
  echo "FAIL  $MODEL not in /v1/models"
fi
echo

# 2. Non-streaming request, which is what CloudBrain sends.
echo "--- non-streaming completion (what the app sends)"
success=0
for i in $(seq 1 "$RUNS"); do
  body=$(printf '{"model":"%s","stream":false,"messages":[{"role":"system","content":"%s"},{"role":"user","content":"hello"}],"max_tokens":80}' \
    "$MODEL" "$SYSTEM")

  start=$(python3 -c 'import time;print(time.time())')
  out=$(curl -s -m "$TIMEOUT" -X POST "$BASE_URL/v1/chat/completions" \
        -H "authorization: Bearer $API_KEY" -H 'content-type: application/json' \
        -d "$body" -w '\n__STATUS__%{http_code}')
  end=$(python3 -c 'import time;print(time.time())')
  elapsed=$(python3 -c "print(f'{$end-$start:.1f}')")

  status=$(printf '%s' "$out" | grep -o '__STATUS__[0-9]*' | sed 's/__STATUS__//')
  payload=$(printf '%s' "$out" | sed 's/__STATUS__[0-9]*$//')

  if printf '%s' "$payload" | grep -q '^data:'; then
    echo "  run$i ${elapsed}s HTTP $status  FAIL: returned SSE, not JSON"
    continue
  fi

  text=$(printf '%s' "$payload" | python3 -c '
import json,sys
try:
    d=json.load(sys.stdin)
except Exception:
    print(""); raise SystemExit
c=d.get("choices",[{}])[0].get("message",{}) or {}
print((c.get("content") or "").strip())
' 2>/dev/null)

  if [ "$status" != "200" ]; then
    echo "  run$i ${elapsed}s HTTP $status  FAIL: $(printf '%s' "$payload" | head -c 90)"
    continue
  fi

  if [ -z "$text" ]; then
    echo "  run$i ${elapsed}s HTTP 200  FAIL: empty content"
    continue
  fi

  success=$((success+1))
  echo "  run$i ${elapsed}s HTTP 200  ok  \"$(printf '%s' "$text" | cut -c1-60)\""
done

echo
echo "--- verdict"
if [ "$success" -eq "$RUNS" ]; then
  echo "PASS  $MODEL answered $success/$RUNS non-streaming"
elif [ "$success" -gt 0 ]; then
  echo "FLAKY $MODEL answered $success/$RUNS non-streaming — not safe for a pet"
else
  echo "FAIL  $MODEL answered 0/$RUNS non-streaming"
fi
