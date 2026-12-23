#!/usr/bin/env bash
# Installs a signature-checked Tor Browser release into /opt/tor-browser.
set -euo pipefail
version=$1
# Tor Browser Developers (signing key), https://support.torproject.org/tbb/how-to-verify-signature/
fingerprint=EF6E286DDA85EA2A4BA7DE684E2C6E8793298290
file=tor-browser-linux-x86_64-$version.tar.xz

work=$(mktemp -d)
export GNUPGHOME=$work/gnupg
mkdir -m 700 "$GNUPGHOME"
cd "$work"

# dist drops superseded releases; archive keeps them all
for base in https://dist.torproject.org/torbrowser https://archive.torproject.org/tor-package-archive/torbrowser; do
  if curl -fsSL --retry 3 -O "$base/$version/$file" -O "$base/$version/$file.asc"; then break; fi
done

gpg --batch --quiet --auto-key-locate nodefault,wkd --locate-keys torbrowser@torproject.org >/dev/null
gpg --batch --status-fd 1 --verify "$file.asc" "$file" | grep -qE "^\[GNUPG:\] VALIDSIG .* $fingerprint\$"

mkdir -p /opt/tor-browser
tar -xJf "$file" -C /opt/tor-browser --strip-components=1
chown -R 1000:0 /opt/tor-browser

# One maximised app: no panel, plain background
conf=/home/kasm-default-profile/.config/xfce4/xfconf
cp "$conf"/single-application-xfce-perchannel-xml/* "$conf"/xfce-perchannel-xml/
# That profile has no title bar buttons. Add maximise and close, but not minimise:
# without a panel a minimised window can't be brought back
grep -q 'name="button_layout" type="string" value="|"' "$conf"/xfce-perchannel-xml/xfwm4.xml
sed -i '/name="button_layout"/s/value="|"/value="|MC"/' "$conf"/xfce-perchannel-xml/xfwm4.xml
apt-get remove -y xfce4-panel
rm -rf "$work"
