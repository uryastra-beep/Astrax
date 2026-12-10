#!/usr/bin/env bash
# Hyprland sometimes kills astrax-app-switcher ("error in client communication")
# and nothing brought it back -- ALT+Tab/Menu stayed dead until a restart.
# Checks every 10s and relaunches it if it isn't running.
# perf: `qs list --all` costs ~160 ms of CPU (it walks every dead instance); while the PID that listing
# returned is still astrax-app-switcher it is not run again. Otherwise the usual check.
pid=""
while true; do
    sleep 10
    if [ -n "$pid" ] && grep -qa "astrax-app-switcher" "/proc/$pid/cmdline" 2>/dev/null; then
        continue
    fi
    out=$(qs list --all 2>/dev/null)
    if ! printf '%s\n' "$out" | grep -q "astrax-app-switcher/shell.qml"; then
        pid=""
        mkdir -p ~/.local/state/astrax-app-switcher
        qs -c astrax-app-switcher -d > /tmp/astrax-app-switcher.log 2>&1
        echo "$(date '+%F %T') app-switcher relaunched" >> /tmp/app-switcher-watchdog.log
    else
        pid=$(printf '%s\n' "$out" | awk '/^Instance/{p=""} /Process ID:/{p=$3} /astrax-app-switcher\/shell.qml/{print p; exit}')
    fi
done
