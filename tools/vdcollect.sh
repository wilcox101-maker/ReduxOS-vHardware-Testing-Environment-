#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# vdcollect.sh: read-only snapshot of what the kernel found on an RG34XX-SP, the same on the real device and on
# the virtual one, so tools/vdcompare.py can set the two side by side.
#
#   sudo bash vdcollect.sh > NAME.vdc        (on the device over SSH or UART, or in the guest)
#
# It only reads: /proc, /sys, debugfs (mounted by systemd at /sys/kernel/debug) and the kernel log. It writes
# nothing but its own output. Each section starts with "### name" and holds sorted lines, so a plain diff of
# two snapshots lines up. Values that differ every boot (counters, uptimes, addresses) are left out.
export LC_ALL=C
D=/sys/kernel/debug
sec() { echo "### $1"; }

sec meta
echo "kernel $(uname -r)"
echo "model $(tr -d '\0' < /proc/device-tree/model 2>/dev/null)"
echo "compatible $(tr '\0' ' ' < /proc/device-tree/compatible 2>/dev/null)"
echo "cmdline-root $(tr ' ' '\n' < /proc/cmdline | grep '^root=')"

# every platform device and the driver bound to it (drivers/base/dd.c: the "driver" link exists once probe returned 0)
sec platform-drivers
for d in /sys/bus/platform/devices/*; do
	drv=$(readlink "$d/driver" 2>/dev/null); echo "$(basename "$d") ${drv:+$(basename "$drv")}${drv:-none}"
done | sort

# devices still waiting for a supplier (drivers/base/dd.c deferred_devs_show)
sec deferred
cat $D/devices_deferred 2>/dev/null | sort

# probe failures and errors the kernel printed (timestamps cut so both sides line up)
sec kernel-errors
dmesg 2>/dev/null | sed 's/^\[[ 0-9.]*\] //' | grep -E 'probe.*(failed|error)|failed with error|: error -[0-9]+|Unable to|timed out|WARNING:|Oops|BUG:' \
	| sed -E 's/0x[0-9a-f]{8,}/0xADDR/g; s/[0-9]+ ?ms\b/N ms/g' | sort -u

# interrupt lines by name and controller (counts dropped)
sec interrupts
awk 'NR>1 { $1=""; out=""; for (i=2;i<=NF;i++) if ($i !~ /^[0-9]+$/) out=out" "$i; print out }' /proc/interrupts | sed 's/^ *//; s/:usb[0-9]*$/:usbN/' | sort

# regulators: name, state, voltage as the driver set them (drivers/regulator/core.c sysfs)
sec regulators
for r in /sys/class/regulator/regulator.*; do
	echo "$(cat $r/name 2>/dev/null) state=$(cat $r/state 2>/dev/null) uV=$(cat $r/microvolts 2>/dev/null) users=$(cat $r/num_users 2>/dev/null)"
done | sort

# every clock and its rate (drivers/clk/clk.c clk_summary: name enable prepare protect rate ...); enable counts change with runtime PM (seen between two boots of the model), so they are left out
sec clocks
awk 'NR>2 && NF>=5 { print $1, "rate="$5 }' $D/clk/clk_summary 2>/dev/null | sort

sec input
grep '^N: Name=' /proc/bus/input/devices 2>/dev/null | sort

sec sound
cat /proc/asound/cards 2>/dev/null | sed -n 's/^ *[0-9]* \[\(.*\)\].*/\1/p' | sed 's/ *$//' | sort

sec drm
for c in /sys/class/drm/card*-*; do
	[ -e "$c/status" ] && echo "$(basename "$c") $(cat $c/status) $(head -1 $c/modes 2>/dev/null)"
done | sort
ls /sys/class/drm 2>/dev/null | grep -E '^(card|renderD)[0-9]+$' | sort

# hosts by their platform device (the mmcN numbers follow probe order, which differs between boots)
sec mmc
for h in /sys/class/mmc_host/mmc*; do
	[ -e "$h" ] || continue
	n=$(basename "$h"); dev=$(basename "$(readlink -f "$h/device")")
	for c in "$h"/"$n":*; do [ -e "$c" ] && echo "$dev card type=$(cat $c/type 2>/dev/null)"; done
	[ -r "$D/$n/ios" ] && echo "$dev $(grep -E 'timing spec|bus width|signal voltage' "$D/$n/ios" | sed 's/^ *//; s/\t/ /g' | tr '\n' ';')"
done | sort

sec radios
echo "wlan0 $([ -e /sys/class/net/wlan0 ] && echo present || echo absent)"
echo "hci0 $([ -e /sys/class/bluetooth/hci0 ] && echo present || echo absent)"
dmesg 2>/dev/null | sed 's/^\[[ 0-9.]*\] //' | grep -E 'rtw_8821cs .*Firmware version|RTL: fw version|RTL: examining' | sort -u

sec cpufreq
cat /sys/devices/system/cpu/cpufreq/policy0/scaling_driver 2>/dev/null
echo "available $(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_available_frequencies 2>/dev/null)"

sec thermal
for z in /sys/class/thermal/thermal_zone*; do echo "$(cat $z/type 2>/dev/null)"; done | sort

sec power
cat /sys/power/state /sys/power/mem_sleep 2>/dev/null
for p in /sys/class/power_supply/*; do echo "$(basename "$p") type=$(cat $p/type 2>/dev/null)"; done | sort

sec modules
awk '{print $1}' /proc/modules 2>/dev/null | sort
