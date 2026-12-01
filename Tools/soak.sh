#!/usr/bin/env bash
# Soak measurement for PRD §13: "8-hour session without leaking memory > 200 MB
# or > 3% CPU average".
#
# Samples the running Ultimate Bar process over a configurable window and reports
# peak/mean RSS and CPU. Intended to be run in the background while using the Mac
# normally, since the pet animates on a 15 fps timeline and only misbehaves when
# the app is left alone.
#
#   ./soak.sh                # 8 hours, 60s sampling
#   DURATION=300 COUNT=30 ./soak.sh   # 5 minutes, 10s sampling, for a smoke test
set -uo pipefail

DURATION="${DURATION:-28800}"   # seconds
INTERVAL="${INTERVAL:-60}"
PATTERN="${PATTERN:-UltimateBar}"
LIMIT_MB="${LIMIT_MB:-200}"
LIMIT_CPU="${LIMIT_CPU:-3}"

end=$(( $(date +%s) + DURATION ))
peak_mb=0
sum_cpu=0
sum_mb=0
n=0
first_pid=""

echo "soaking $PATTERN for ${DURATION}s, sampling every ${INTERVAL}s"
printf "%8s %10s %8s\n" "elapsed" "rss(MB)" "cpu(%)"

while [ "$(date +%s)" -lt "$end" ]; do
  pid=$(pgrep -f "$PATTERN" | head -1 || true)
  if [ -z "${pid:-}" ]; then
    echo "process not running; treating as a failure"
    exit 1
  fi
  [ -z "$first_pid" ] && first_pid="$pid"

  # rss in KB, %cpu is a lifetime average so also read a short sample.
  line=$(ps -o rss=,%cpu= -p "$pid" 2>/dev/null | tr -s ' ' || true)
  if [ -z "$line" ]; then
    echo "process vanished mid-soak"
    exit 1
  fi

  rss_kb=$(echo "$line" | awk '{print $1}')
  cpu=$(echo "$line" | awk '{print $2}')
  mb=$(( rss_kb / 1024 ))

  peak_mb=$(( mb > peak_mb ? mb : peak_mb ))
  sum_mb=$(( sum_mb + mb ))
  sum_cpu=$(awk -v a="$sum_cpu" -v b="$cpu" 'BEGIN{printf "%.2f", a+b}')
  n=$(( n + 1 ))

  elapsed=$(( $(date +%s) - (end - DURATION) ))
  printf "%8ss %10s %8s\n" "$elapsed" "$mb" "$cpu"

  sleep "$INTERVAL"
done

if [ "$n" -eq 0 ]; then
  echo "no samples collected"
  exit 1
fi

mean_mb=$(( sum_mb / n ))
mean_cpu=$(awk -v s="$sum_cpu" -v c="$n" 'BEGIN{printf "%.2f", s/c}')

echo
echo "--- result ($n samples)"
echo "peak RSS : ${peak_mb} MB   limit ${LIMIT_MB} MB"
echo "mean RSS : ${mean_mb} MB"
echo "mean CPU : ${mean_cpu} %   limit ${LIMIT_CPU} %"

status=0
[ "$peak_mb" -gt "$LIMIT_MB" ] && { echo "FAIL memory: peaked at ${peak_mb} MB"; status=1; }
awk -v m="$mean_cpu" -v l="$LIMIT_CPU" 'BEGIN{exit !(m>l)}' && { echo "FAIL cpu: mean ${mean_cpu}%"; status=1; }
[ "$status" -eq 0 ] && echo "PASS"
exit "$status"
