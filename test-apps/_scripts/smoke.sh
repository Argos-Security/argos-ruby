#!/bin/bash
# Smoke-test a single backend on a given port.
#
# Usage:  smoke.sh <port> <label>   (server must already be listening)
#
# Host defaults to 127.0.0.1 — `localhost` can resolve to ::1 first on some
# runners while the app is bound to IPv4 only.
set -u
PORT="${1:?port required}"
LABEL="${2:-test}"
HOST="${SMOKE_HOST:-127.0.0.1}"

ok="✓"
fail="✗"

# Prints the HTTP status code, or "000" when the request never completed.
# The first request after boot can be slow while the SDK loads its spec, so
# every probe gets a generous timeout and a few attempts.
request() {
  local method="$1" path="$2" data="${3:-}"
  local code="" attempt

  for attempt in 1 2 3; do
    if [[ "$method" == "POST" ]]; then
      code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 -X POST \
        -H "content-type: application/json" -d "$data" \
        "http://$HOST:$PORT$path" 2>/dev/null) || code=""
    else
      code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 \
        "http://$HOST:$PORT$path" 2>/dev/null) || code=""
    fi
    [[ -n "$code" && "$code" != "000" ]] && break
    sleep 1
  done

  echo "${code:-000}"
}

c1=$(request GET  "/")
c2=$(request GET  "/api/todos")
c3=$(request POST "/api/todos" '{"text":"hello"}')

mark() {
  case "$1" in
    2*) echo -n "$ok $1" ;;
    *)  echo -n "$fail $1" ;;
  esac
}

echo "[$LABEL]  /=$(mark "$c1")  /api/todos=$(mark "$c2")  POST=$(mark "$c3")"

# Exit 0 only if all three were 2xx
[[ $c1 = 2* && $c2 = 2* && $c3 = 2* ]]
