#!/usr/bin/env bash
# Usage: pkexec bash install-sddm.sh <user>
# Installs the astrax SDDM theme and activates it. The previous one is kept as a backup.
set -euo pipefail
U="${1:?user}"
HERE="$(cd "$(dirname "$0")" && pwd)"
T=/usr/share/sddm/themes/astrax
rm -rf "$T"; mkdir -p "$T"
cp -a "$HERE/astrax/." "$T/"
chmod 755 "$T"; chmod 644 "$T"/*
chown "$U":"$U" "$T/bg.png"
if [ -f /etc/sddm.conf.d/10-material-you.conf ]; then
  mv /etc/sddm.conf.d/10-material-you.conf /etc/sddm.conf.d/10-material-you.conf.bak
fi
cat > /etc/sddm.conf.d/10-astrax.conf <<'CONF'
[Theme]
Current=astrax
ThemeDir=/usr/share/sddm/themes

[General]
InputMethod=
CONF
echo "astrax installed. To revert: pkexec sh -c 'rm /etc/sddm.conf.d/10-astrax.conf; mv /etc/sddm.conf.d/10-material-you.conf.bak /etc/sddm.conf.d/10-material-you.conf'"
