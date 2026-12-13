#!/usr/bin/env sh
# Wait until each URL answers with any HTTP status (the service is listening). Usage: wait-for.sh URL...
for url in "$@"; do
  i=0
  until [ "$(curl -s -o /dev/null -w '%{http_code}' "$url")" != "000" ]; do
    i=$((i+1)); [ $i -gt 90 ] && echo "timeout waiting for $url" && exit 1
    sleep 2
  done
  echo "ready: $url"
done
