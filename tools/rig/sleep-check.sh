#!/bin/bash
# Whether the desktop still draws after a system sleep: run on the machine once it has woken (after `pmset sleepnow` and a key, or a wake packet).
# Exit 1 with what is wrong. After a failed wake the desktop can flash: the displays are put to sleep at once; restart the machine then.
#   bash tools/rig/sleep-check.sh
wakes=$(pmset -g log | grep -c "Wake from Normal Sleep")
caffeinate -u -t 3 &
sleep 25   # (a stuck job is given up after 2 s; the first came 3 to 25 s after the wake)
fail() { pmset displaysleepnow; echo "FAILED: $*"; exit 1; }
[ "$wakes" -gt 0 ] || { echo "this machine has not slept: only one sleep a boot works with pmset sleepnow"; exit 2; }
hang=$(sudo -n /sbin/dmesg | grep -a "did not finish\|submissions are refused" | grep -a -v "vulkan: video" | tail -1)
[ -z "$hang" ] || fail "${hang:0:200}"
busy=$(sysctl -n debug.rdna4_gfxoff | grep -o "GFX activity [0-9]*" | grep -o "[0-9]*$")
shot=$(mktemp -t sleep-check).png
screencapture -x "$shot" || { echo "no screenshot: run it where screen recording is allowed"; exit 2; }
bytes=$(stat -f %z "$shot"); rm -f "$shot"
[ "$bytes" -ge 100000 ] || fail "a blank screenshot ($bytes bytes), GFX $busy % busy"
echo "PASS: $wakes wake(s) in the power log, screenshot $bytes bytes, GFX $busy % busy"
