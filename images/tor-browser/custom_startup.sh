#!/usr/bin/env bash
# Run by Kasm once the desktop is up. Reopens the browser if it is closed.
/usr/bin/desktop_ready
MAXIMIZE=true MAXIMIZE_NAME="Tor Browser" bash "$STARTUPDIR/maximize_window.sh" &
while true; do
  /opt/tor-browser/Browser/start-tor-browser
  sleep 1
done
