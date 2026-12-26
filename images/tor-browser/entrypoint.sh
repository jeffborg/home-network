#!/usr/bin/env bash
# Adapts KasmVNC's web client to being served by ShinyProxy.
set -euo pipefail
path=${SHINYPROXY_PUBLIC_PATH:-}
path=${path#/}
path=${path%/}
export KASM_VNC_PATH=/tmp/kasmvnc
mkdir -p "$KASM_VNC_PATH"
cp -r /usr/share/kasmvnc/www "$KASM_VNC_PATH/"

# patch <old> <new>: literal replace, failing loudly if a Kasm update moves it
patch() {
  grep -qF "$1" "$KASM_VNC_PATH"/www/assets/ui-*.js || { echo "KasmVNC client changed, not found: $1" >&2; exit 1; }
  sed -i "s#$1#$2#" "$KASM_VNC_PATH"/www/assets/ui-*.js
}
# It opens its websocket at the site root; each session lives under its own path
patch 'initSetting("path","websockify")' "initSetting(\"path\",\"${path:+$path/}websockify\")"
# In a frame it expects Kasm Workspaces to drive it, and turns off resizing,
# the clipboard and the control bar
patch 'try{return window.self!==window.top}' 'try{return false}'
# Its on-screen keyboard button is off by default; a phone can't type without it
patch 'initSetting("virtual_keyboard_visible",!1)' 'initSetting("virtual_keyboard_visible",matchMedia("(pointer: coarse)").matches)'
# touch.js handles presses of it
patch 'n.dt<150&&o.toggleVirtualKeyboard()' 'void 0'
# Firefox on macOS shows a black screen when sent H.264; give it images
patch 'if(i==="image")' 'if(i==="image"||/Mac OS X.*Firefox/.test(navigator.userAgent))'

sed -i 's#</head>#<script src="audio.js"></script><script src="touch.js"></script></head>#' "$KASM_VNC_PATH/www/index.html"
grep -q audio.js "$KASM_VNC_PATH/www/index.html"

exec /dockerstartup/kasm_default_profile.sh /dockerstartup/vnc_startup.sh /dockerstartup/kasm_startup.sh "$@"
