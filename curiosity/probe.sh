#!/usr/bin/env bash
# usage: curiosity/probe.sh <logfile>
# columns: epoch utc_time root_status menu_status version
source "$(dirname "$0")/env.sh"
while true; do
  epoch=$(date +%s); ts=$(date -u +%H:%M:%S)
  out=$(curl -s -m 5 -w ' %{http_code}' "$BASE/"); rcode=${out##* }
  ver=$(printf '%s' "${out% *}" | jq -r '.version // "-"' 2>/dev/null); ver=${ver:--}
  mcode=$(curl -s -m 5 -o /dev/null -w '%{http_code}' "$BASE/api/order/menu")
  echo "$epoch $ts $rcode $mcode $ver" >> "$1"
  sleep 1
done
