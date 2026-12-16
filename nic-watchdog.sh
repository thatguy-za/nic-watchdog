#!/bin/sh
# nic-watchdog: reload a network driver when a NIC loses link and does not recover.
# Settings come from /etc/default/nic-watchdog (see the file for what each one does).

CONFIG="${NIC_WATCHDOG_CONFIG:-/etc/default/nic-watchdog}"
NET_SYSFS="${NIC_WATCHDOG_SYSFS:-/sys/class/net}"

IFACE=nic0
DRIVER=e1000e
WAIT=90
MAX_RELOADS=5
POST_RELOAD="ifreload -a"
# shellcheck disable=SC1090
[ -r "$CONFIG" ] && . "$CONFIG"

up() { [ "$(cat "$NET_SYSFS/$IFACE/carrier" 2>/dev/null)" = "1" ]; }

reload_driver() {
  logger -t nic-watchdog "$IFACE has no link after ${WAIT}s, reloading $DRIVER (attempt $tries of $MAX_RELOADS)"
  modprobe -r "$DRIVER"; sleep 5; modprobe "$DRIVER"; sleep 5
  [ -n "$POST_RELOAD" ] && sh -c "$POST_RELOAD"
}

tries=0

# "start" forces one check at boot; after that every kernel link event triggers one.
{ echo start; exec ip -o monitor link; } | while read -r _; do
  if up; then tries=0; continue; fi
  while ! up && [ "$tries" -lt "$MAX_RELOADS" ]; do
    sleep "$WAIT"
    up && break
    tries=$((tries + 1))
    reload_driver
  done
  up && tries=0
done
