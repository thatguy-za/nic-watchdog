#!/bin/sh
# shellcheck disable=SC1091,SC2012
# Install nic-watchdog. Run as root from the repository directory.
set -eu

[ "$(id -u)" = 0 ] || { echo "Run as root." >&2; exit 1; }
command -v systemctl >/dev/null || { echo "systemd is required." >&2; exit 1; }
command -v ip >/dev/null || { echo "'ip' (iproute2) is required." >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)

# Read the settings that will be used: the existing config if there is one.
IFACE=nic0; DRIVER=e1000e
if [ -r /etc/default/nic-watchdog ]; then . /etc/default/nic-watchdog
else . "$here/nic-watchdog.default"; fi

[ -e "/sys/class/net/$IFACE" ] || {
  echo "Interface '$IFACE' not found. Edit nic-watchdog.default (or /etc/default/nic-watchdog) first." >&2
  echo "Interfaces here: $(ls /sys/class/net | tr '\n' ' ')" >&2
  exit 1
}
modinfo "$DRIVER" >/dev/null 2>&1 || { echo "Driver '$DRIVER' is not a kernel module on this system." >&2; exit 1; }

install -m 0755 "$here/nic-watchdog.sh" /usr/local/sbin/nic-watchdog.sh
install -m 0644 "$here/nic-watchdog.service" /etc/systemd/system/nic-watchdog.service
if [ -e /etc/default/nic-watchdog ]; then
  echo "Keeping your existing /etc/default/nic-watchdog"
else
  install -m 0644 "$here/nic-watchdog.default" /etc/default/nic-watchdog
fi

systemctl daemon-reload
systemctl enable --now nic-watchdog
systemctl --no-pager status nic-watchdog | head -5
echo
echo "Installed. Watching $IFACE, reloading $DRIVER after the link is down for a while."
echo "Log: journalctl -t nic-watchdog"
