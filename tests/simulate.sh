#!/bin/sh
# shellcheck disable=SC2016
# Runs nic-watchdog.sh against mocked commands and a fake /sys. No root, no real NIC.
# Usage: sh tests/simulate.sh
here=$(cd "$(dirname "$0")/.." && pwd)
fail=0

run() { # name, initial carrier, expected reloads
  name=$1; carrier=$2; want=$3
  t=$(mktemp -d); mkdir -p "$t/bin" "$t/sys/nic0"
  echo "$carrier" > "$t/sys/nic0/carrier"; : > "$t/log"
  printf 'IFACE=nic0\nDRIVER=e1000e\nWAIT=90\nMAX_RELOADS=3\nPOST_RELOAD="ifreload -a"\n' > "$t/conf"

  # events: the boot "start" check is added by the script; these are extra kernel events
  printf '#!/bin/sh\nfor i in 1 2 3; do echo "event $i"; done\n' > "$t/bin/ip"
  printf '#!/bin/sh\necho "$0 $*" >> %s/log\n' "$t" > "$t/bin/logger"
  printf '#!/bin/sh\n[ "$1" = "-r" ] && echo reload >> %s/log\nexit 0\n' "$t" > "$t/bin/modprobe"
  if [ "$name" = "recovers-after-reload" ]; then
    printf '#!/bin/sh\necho 1 > %s/sys/nic0/carrier\n' "$t" > "$t/bin/ifreload"
  else
    printf '#!/bin/sh\nexit 0\n' > "$t/bin/ifreload"
  fi
  if [ "$name" = "short-blip" ]; then
    printf '#!/bin/sh\n[ "$1" = 90 ] && echo 1 > %s/sys/nic0/carrier\nexit 0\n' "$t" > "$t/bin/sleep"
  else
    printf '#!/bin/sh\nexit 0\n' > "$t/bin/sleep"
  fi
  chmod +x "$t"/bin/*

  PATH="$t/bin:$PATH" NIC_WATCHDOG_CONFIG="$t/conf" NIC_WATCHDOG_SYSFS="$t/sys" \
    timeout 10 sh "$here/nic-watchdog.sh"
  got=$(grep -c '^reload$' "$t/log")
  if [ "$got" = "$want" ]; then echo "ok   $name: $got reload(s)"
  else echo "FAIL $name: wanted $want reload(s), got $got"; fail=1; fi
  rm -rf "$t"
}

run healthy-link           1 0   # link up, events arrive: nothing happens
run short-blip             0 0   # down, but back before WAIT ends: nothing happens
run recovers-after-reload  0 1   # down, one reload fixes it: exactly one reload
run link-stays-down        0 3   # never recovers: stops at MAX_RELOADS, no endless loop

exit $fail
