#!/usr/bin/env bash
# Run by Kasm once the desktop is up. Reopens the browser if it is closed.
/usr/bin/desktop_ready
MAXIMIZE=true MAXIMIZE_NAME="Tor Browser" bash "$STARTUPDIR/maximize_window.sh" &
# Tor tries once and then asks for a bridge, so hold it until the network is up:
# the VPN tunnel can need a few seconds to recover after a slow image pull.
if [ -n "${WAIT_FOR_HOST:-}" ]; then
  until getent hosts "$WAIT_FOR_HOST" >/dev/null || [ "$SECONDS" -ge 60 ]; do sleep 1; done
fi
while true; do
  /opt/tor-browser/Browser/start-tor-browser
  sleep 1
done
