#!/usr/bin/env bash
# Run by Kasm once the desktop is up. Reopens the browser if it is closed.
/usr/bin/desktop_ready
# The pod has no sound card, so apps play into a dummy one that audio.py records
pulseaudio --daemonize --exit-idle-time=-1 -n -L module-native-protocol-unix \
  -L "module-null-sink sink_name=desktop rate=48000 channels=2"
/dockerstartup/audio.py &
# Kasm's maximize_window.sh never stops, which undoes the user's restore. Stop after
# 10 tries: one alone can land before the new window is ready and be lost.
maximize() {
  local tries=0
  while [ "$tries" -lt 10 ]; do
    wmctrl -r "Tor Browser" -b add,maximized_vert,maximized_horz && tries=$((tries + 1))
    sleep 1
  done
}
# Tor tries once and then asks for a bridge, so hold it until the network is up:
# the VPN tunnel can need a few seconds to recover after a slow image pull.
if [ -n "${WAIT_FOR_HOST:-}" ]; then
  until getent hosts "$WAIT_FOR_HOST" >/dev/null || [ "$SECONDS" -ge 60 ]; do sleep 1; done
fi
while true; do
  maximize 2>/dev/null &
  /opt/tor-browser/Browser/start-tor-browser
  sleep 1
done
