#!/usr/bin/env bash
# KasmVNC opens its websocket at the site root, but ShinyProxy serves each
# session under its own path, so point the web client there.
set -euo pipefail
path=${SHINYPROXY_PUBLIC_PATH:-}
path=${path#/}
path=${path%/}
export KASM_VNC_PATH=/tmp/kasmvnc
mkdir -p "$KASM_VNC_PATH"
cp -r /usr/share/kasmvnc/www "$KASM_VNC_PATH/"
old='initSetting("path","websockify")'
grep -qF "$old" "$KASM_VNC_PATH"/www/assets/ui-*.js || { echo "KasmVNC client changed: websocket path not found" >&2; exit 1; }
sed -i "s#$old#initSetting(\"path\",\"${path:+$path/}websockify\")#" "$KASM_VNC_PATH"/www/assets/ui-*.js
exec /dockerstartup/kasm_default_profile.sh /dockerstartup/vnc_startup.sh /dockerstartup/kasm_startup.sh "$@"
