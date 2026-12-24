# Stable Tor Browser on Kasm's web desktop; Kasm's own tor-browser image ships alphas.
FROM docker.io/kasmweb/core-ubuntu-noble:1.19.0

# renovate: datasource=custom.tor-browser depName=tor-browser
ARG TOR_BROWSER_VERSION=16.0.4

USER root
COPY install.sh /tmp/install.sh
RUN bash /tmp/install.sh "$TOR_BROWSER_VERSION" && rm /tmp/install.sh
COPY --chown=1000:0 user.js /opt/tor-browser/Browser/TorBrowser/Data/Browser/profile.default/user.js
COPY --chmod=755 custom_startup.sh /dockerstartup/custom_startup.sh
COPY --chmod=755 entrypoint.sh /entrypoint.sh
COPY --chmod=755 audio.py /dockerstartup/audio.py
COPY audio.js touch.js /usr/share/kasmvnc/www/

# KASM_SVC_AUDIO needs a player only Kasm Workspaces has; audio.py replaces it.
# No TLS or password on the desktop: ShinyProxy fronts it, and a NetworkPolicy
# lets nothing else reach it.
ENV VNCOPTIONS="-PreferBandwidth -DynamicQualityMin=4 -DynamicQualityMax=7 -DLP_ClipDelay=0 -sslOnly=0 -disableBasicAuth" \
    KASM_SVC_AUDIO=0 \
    KASM_SVC_AUDIO_INPUT=0 \
    KASM_SVC_UPLOADS=0 \
    KASM_SVC_GAMEPAD=0 \
    KASM_SVC_WEBCAM=0 \
    KASM_SVC_PRINTER=0 \
    KASM_SVC_SMARTCARD=0

USER 1000
ENTRYPOINT ["/entrypoint.sh"]
CMD ["--wait"]
