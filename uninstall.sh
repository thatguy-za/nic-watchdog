#!/bin/sh
# Remove nic-watchdog. Run as root. Add --purge to delete /etc/default/nic-watchdog too.
set -eu
[ "$(id -u)" = 0 ] || { echo "Run as root." >&2; exit 1; }

systemctl disable --now nic-watchdog 2>/dev/null || true
rm -f /etc/systemd/system/nic-watchdog.service /usr/local/sbin/nic-watchdog.sh
[ "${1:-}" = "--purge" ] && rm -f /etc/default/nic-watchdog
systemctl daemon-reload
echo "nic-watchdog removed."
