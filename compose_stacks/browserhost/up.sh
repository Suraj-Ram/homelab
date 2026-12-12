#!/usr/bin/env bash
# Start every browserhost instance that already has an env file.
#
# Create the instance file before running this script. The script does not
# create env files or profile directories.
#
#   instances/2.env
#   INSTANCE=2
#   PROFILE_PATH=/mnt/user/appdata/browserhost/2/profile
#
# Then, from this directory:
#
#   ./up.sh
#
# That file becomes compose project browserhost-2. The container is
# browserhost-2 and the viewer is browser-2.surajram.online. Docker creates
# the profile directory on first start and Chromium fills it. The script also
# runs compose up for every other file in instances/. It creates the shared
# browser-cdp and browser-egress networks if they are missing. traefik-net
# must already exist.
set -euo pipefail
cd "$(dirname "$0")"

if docker network inspect browser-cdp >/dev/null 2>&1; then
  internal="$(docker network inspect browser-cdp --format '{{.Internal}}')"
  if [[ "$internal" != "true" ]]; then
    echo "browser-cdp exists but is not internal" >&2
    exit 1
  fi
else
  docker network create --internal browser-cdp
fi

if ! docker network inspect browser-egress >/dev/null 2>&1; then
  docker network create browser-egress
fi

shopt -s nullglob
files=(instances/*.env)
if [[ ${#files[@]} -eq 0 ]]; then
  echo "no files in instances/" >&2
  exit 1
fi

for envfile in "${files[@]}"; do
  instance="$(sed -n 's/^INSTANCE=//p' "$envfile" | head -n 1)"
  if [[ -z "$instance" ]]; then
    echo "$envfile has no INSTANCE" >&2
    exit 1
  fi
  docker compose --env-file "$envfile" -p "browserhost-${instance}" up -d
done
