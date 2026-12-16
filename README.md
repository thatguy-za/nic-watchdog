# nic-watchdog

Reloads a network driver when a NIC loses link and doesn't get it back. Built for Intel I219-LM
ports (`e1000e`) on Proxmox VE.

## The problem

After a long link loss, such as a switch reboot, `e1000e` can stay dead (`Link detected: no`,
`Hardware Error` in the log) until the driver is reloaded or the node rebooted. nic-watchdog
waits for the link to stay down for 90 seconds, then reloads the driver.

Check whether this is your fault:

```sh
journalctl -k | grep -E 'e1000e.*(Hardware Error|Link is Down)'
```

`Detected Hardware Unit Hang` is a different fault (the TSO bug; update your kernel).

## Install

On the affected node, as root:

```sh
git clone https://github.com/thatguy-za/nic-watchdog && cd nic-watchdog
# check the interface and driver names first
ip -br link; ethtool -i nic0 | grep driver
sh install.sh
```

Settings live in `/etc/default/nic-watchdog`:

| Setting | Default | Meaning |
|---|---|---|
| `IFACE` | `nic0` | Interface to watch |
| `DRIVER` | `e1000e` | Kernel module to reload |
| `WAIT` | `90` | Seconds the link must be down before reloading |
| `MAX_RELOADS` | `5` | Most reloads in a row while the link stays down |
| `POST_RELOAD` | `ifreload -a` | Run after the reload; empty for none |

Restart after editing: `systemctl restart nic-watchdog`. Remove with `sh uninstall.sh`
(`--purge` also deletes the config).

## Test it

Unplug the cable for three minutes, plug it back in, then run `journalctl -t nic-watchdog`.
You should see one `reloading e1000e` line. `sh tests/simulate.sh` tests the script without root
or a real NIC.

## Limits

- It's a workaround, not a fix.
- It only reacts to no link, not to a link that is up but passing no traffic.
- A reload drops every port on that driver, so have console access.

## Already tried, didn't help

Disabling EEE, TSO or GSO; changing link speed on the switch; PCI runtime power management;
`ethtool -r`; `ip link set down/up`. Not tried: `pcie_aspm=off` and a BIOS update.

## Tested on

HP EliteDesk 800 G6 Mini (I219-LM `8086:0d4c`), BIOS S21 02.22.00, Proxmox VE 9, kernel
7.0.14-32-pve, with the cable pulled. Not yet tested through a real switch restart.

## Licence

MIT
