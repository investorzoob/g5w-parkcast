#!/system/bin/sh
# park_check_on.sh - Turns ParkCast's parking check back on after testing, by removing
# /data/nemesis/apps/airplay.receiver/config/receiver.conf (a missing file means the check is on, AIR-063(b)),
# then restarts ParkCast. Undoes park-check-off (OD-209).
#
# RUN: copy this folder's NEMESIS.data to the drive root, insert, tap Yes, wait for "Park check ON".
# Log: park-check-on.log on the stick. Removes the root NEMESIS.data when it starts.
# Toolbox only: no awk, sed, printf, busybox or here-documents.
#
# PARKCAST_TEST_ROOT is for PC dry runs only; it is unset on the unit.
ROOT=${PARKCAST_TEST_ROOT:-}
PATH=$ROOT/data/nemesis/bin:$ROOT/sbin:$ROOT/vendor/bin:$ROOT/system/sbin:$ROOT/system/bin:$ROOT/system/xbin
LD_LIBRARY_PATH=/vendor/lib:/system/lib
export PATH LD_LIBRARY_PATH

PKG=parkcast.receiver
COMPONENT=$PKG/.ReceiverActivity
CONF=$ROOT/data/nemesis/apps/airplay.receiver/config/receiver.conf
USB=$(pwd)
LOG=$USB/park-check-on.log

say() {
  echo "$*"
  echo "$*" >> "$LOG"
}
toast() {
  am broadcast -a com.hkmc.intent.action.TOAST -e com.hkmc.intent.extra.TOAST_MESSAGE "$1" \
    --ez com.hkmc.intent.extra.TOAST_POPUPSHOWING true >/dev/null 2>&1
}

if [ -f "$USB/NEMESIS.data" ] && cmp "$USB/NEMESIS.data" "$USB/tools/park-check-on/NEMESIS.data" >/dev/null 2>&1; then
  rm "$USB/NEMESIS.data" && say "removed root NEMESIS.data"
fi
say "park check on start $(date '+%Y-%m-%d %H:%M:%S')"
if [ -e "$CONF" ]; then
  if ! rm "$CONF"; then
    say "cannot remove $CONF; the parking check may still be off"
    toast "Park check NOT restored: see park-check-on.log"
    sync
    exit 1
  fi
  say "removed $CONF"
else
  say "no receiver.conf: the parking check was already on"
fi
if [ "$(getprop sys.boot_completed)" = "1" ]; then
  am force-stop "$PKG" >> "$LOG" 2>&1
  am start -n "$COMPONENT" >> "$LOG" 2>&1 || say "restart failed: the check is on at ParkCast's next start"
fi
say "park check on end: parking check is ON"
toast "Park check ON"
sync
exit 0
