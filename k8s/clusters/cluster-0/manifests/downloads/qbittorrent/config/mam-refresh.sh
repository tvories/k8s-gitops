#!/bin/sh
# Registers the pod's VPN exit IP with MyAnonamouse at pod start, then weekly.
# Must run inside the qbittorrent pod: MAM records the IP the request comes from.
#
# MAM may hand back a replacement mam_id, so the saved cookie is tried first and
# MAM_SESSION_STRING (1Password) is the fallback. Failures retry hourly, which is also MAM's
# minimum interval between IP changes.
set -u
umask 077

URL="${MAM_ENDPOINT:-https://t.myanonamouse.net/json/dynamicSeedbox.php}"
JAR="${MAM_COOKIE_JAR:-/config/qBittorrent/mam.cookies}"
WEEK=604800
HOUR=3600

trap 'exit 0' TERM INT

# $1 is a cookie file or "name=value". Sets $code; succeeds only on HTTP 200.
register() {
  rm -f "$JAR.new"
  code=$(curl -sS --max-time 30 -b "$1" -c "$JAR.new" \
    -o /tmp/mam-response -w '%{http_code}' "$URL") || code="curl-failed"
  echo "$(date '+%F %T') HTTP $code $(cat /tmp/mam-response 2>/dev/null)"
  rm -f /tmp/mam-response
  if [ "$code" = 200 ] && grep -q mam_id "$JAR.new" 2>/dev/null; then
    mv "$JAR.new" "$JAR"
  fi
  rm -f "$JAR.new"
  [ "$code" = 200 ]
}

refresh() {
  if [ -s "$JAR" ]; then
    register "$JAR" && return 0
    # Only a rejected session (403) is worth retrying with the original cookie.
    [ "$code" = 403 ] || return 1
    echo "Saved cookie rejected, trying MAM_SESSION_STRING"
  fi
  # Accept the value with or without its "mam_id=" prefix.
  register "mam_id=${MAM_SESSION_STRING#mam_id=}"
}

while :; do
  if refresh; then delay=$WEEK; else delay=$HOUR; fi
  sleep "$delay" &
  wait $!
done
