# nic-watchdog

Reloads a network driver when a NIC loses link and doesn't get it back. Built for Intel I219-LM
ports (`e1000e`) on Proxmox VE that stay dead after the switch they plug into restarts.

## The problem

After a long link loss (a switch reboot or firmware update, or a cable left out for a couple of
minutes), the `e1000e` driver can fail to bring the hardware back up:

- `ethtool nic0` shows `Link detected: no` and `Speed: Unknown!`, even with the cable back in.
- `ethtool -r nic0` and `ip link set nic0 down/up` don't help. They log `nic0: Hardware Error`.
- The node stays offline until it is rebooted.

Reloading the driver clears it:

```sh
modprobe -r e1000e; sleep 5; modprobe e1000e; sleep 5; ifreload -a
```

nic-watchdog runs that for you. It sleeps until the kernel reports a link change (no polling),
waits for the link to stay down for 90 seconds, and then reloads the driver. Short drops that
recover by themselves are left alone.

## Does this apply to you?

Check the log after an outage:

```sh
journalctl -k | grep -E 'e1000e.*(Hardware Error|Link is Down)'
```

If you see `Hardware Error` and the link only comes back after a driver reload or a reboot, this
is likely your problem. If the link comes back by itself, or the log shows `Detected Hardware
Unit Hang` instead, it's a different fault (the unit hang is the TSO bug; update your kernel first).

## Install

On the affected node, as root:

```sh
git clone https://github.com/thatguy-za/nic-watchdog && cd nic-watchdog
# check the interface and driver names first
ip -br link; ethtool -i nic0 | grep driver
sh install.sh
```

The installer refuses to continue if the interface or driver doesn't exist. Settings live in
`/etc/default/nic-watchdog`:

| Setting | Default | Meaning |
|---|---|---|
| `IFACE` | `nic0` | Interface to watch |
| `DRIVER` | `e1000e` | Kernel module to reload |
| `WAIT` | `90` | Seconds the link must stay down before reloading |
| `MAX_RELOADS` | `5` | Most reloads in a row while the link stays down (resets when it returns) |
| `POST_RELOAD` | `ifreload -a` | Command run after the driver is back; empty for none |

Restart after editing: `systemctl restart nic-watchdog`. Remove it with `sh uninstall.sh`
(add `--purge` to delete the config as well).

## Test it

Pull the cable for three minutes, plug it back in, then check:

```sh
journalctl -t nic-watchdog
```

You should see one `reloading e1000e` line about 90 seconds after the link went down, and the
link coming up again when the cable returns.

`sh tests/simulate.sh` runs the script against mocked commands, with no root and no real NIC.

## What it doesn't do

- It doesn't fix the cause. It's a workaround for a driver that can't reinitialise the hardware.
- It only reacts to **no link**. If the link comes back but traffic doesn't flow (seen on one
  other node with the same NIC), it sees nothing wrong and does nothing.
- The driver reload briefly drops the link, so don't point it at an interface you're connected
  through if you can't reach the console.
- It reloads the whole driver, so every port on that driver goes down with it.

## What was tried first

None of these fixed it on the test machine, so you can skip them:

- Disabling EEE (`ethtool --set-eee nic0 eee off`)
- Disabling TSO and GSO (`ethtool -K nic0 tso off gso off`)
- Forcing or auto-negotiating link speed on the switch port
- PCI runtime power management (`power/control` was already `on`)
- `ethtool -r` and `ip link set nic0 down/up`, which only log `Hardware Error`

Not tried: `pcie_aspm=off` (one open report on an I219-V, not confirmed to help) and a BIOS update.

## Tested on

- HP EliteDesk 800 G6 Mini (I219-LM `8086:0d4c`), BIOS S21 02.22.00, Proxmox VE 9, kernel 7.0.14-32-pve.
  With the cable out for about three minutes, the watchdog reloaded the driver once at 90 seconds
  and the link came back about 20 seconds after the cable was reconnected.

Not yet tested through a real switch restart. Reports from other hardware are welcome.

## Licence

MIT
