#!/system/bin/sh
# park_check_off.sh - TESTING ONLY, parked. Turns ParkCast's parking check off by writing
# video.require_park=false to /data/nemesis/apps/airplay.receiver/config/receiver.conf, the switch the
# receiver already reads at every start (AIR-021, AIR-023, AIR-063). With it off, the gate never blocks video:
# not for gear, and not for an unsupported firmware build such as a Stinger's (AIR-021(a)). Then it restarts
# ParkCast so the change takes effect. Undo with park-check-on. Writes only that one file (OD-209).
#
# RUN: ParkCast installed (airplay.receiver). Copy this folder's NEMESIS.data to the drive root, insert, tap Yes,
# wait for "Park check OFF". Log: park-check-off.log on the stick. Removes the root NEMESIS.data when it starts.
# Toolbox only: no awk, sed, printf, busybox or here-documents.
#
# PARKCAST_TEST_ROOT is for PC dry runs only; it is unset on the unit.
ROOT=${PARKCAST_TEST_ROOT:-}
PATH=$ROOT/data/nemesis/bin:$ROOT/sbin:$ROOT/vendor/bin:$ROOT/system/sbin:$ROOT/system/bin:$ROOT/system/xbin
LD_LIBRARY_PATH=/vendor/lib:/system/lib
export PATH LD_LIBRARY_PATH

PKG=parkcast.receiver
COMPONENT=$PKG/.ReceiverActivity
APPDIR=$ROOT/data/nemesis/apps/airplay.receiver
CONFDIR=$APPDIR/config
CONF=$CONFDIR/receiver.conf
USB=$(pwd)
LOG=$USB/park-check-off.log

say() {
  echo "$*"
  echo "$*" >> "$LOG"
}
toast() {
  am broadcast -a com.hkmc.intent.action.TOAST -e com.hkmc.intent.extra.TOAST_MESSAGE "$1" \
    --ez com.hkmc.intent.extra.TOAST_POPUPSHOWING true >/dev/null 2>&1
}
fail() {
  say "$*"
  say "park check off failed"
  toast "Park check NOT changed: see park-check-off.log"
  sync
  exit 1
}

if [ -f "$USB/NEMESIS.data" ] && cmp "$USB/NEMESIS.data" "$USB/tools/park-check-off/NEMESIS.data" >/dev/null 2>&1; then
  rm "$USB/NEMESIS.data" && say "removed root NEMESIS.data"
fi
say "park check off start $(date '+%Y-%m-%d %H:%M:%S')"
if [ "$(getprop sys.boot_completed)" != "1" ]; then
  fail "Android is not up; nothing changed"
fi
if [ ! -d "$APPDIR" ]; then
  fail "ParkCast is not installed ($APPDIR missing); install it first"
fi
if [ ! -d "$CONFDIR" ]; then
  mkdir "$CONFDIR" || fail "cannot make $CONFDIR"
  chmod 0755 "$CONFDIR" || fail "cannot set mode 0755 on $CONFDIR"
fi
echo "video.require_park=false" > "$CONF.tmp" || fail "cannot write $CONF.tmp"
chmod 0644 "$CONF.tmp" || fail "cannot set mode 0644 on $CONF.tmp"
mv "$CONF.tmp" "$CONF" || fail "cannot move $CONF.tmp into place"
echo "video.require_park=false" > "$USB/.park-check-expected.tmp"
if ! cmp "$CONF" "$USB/.park-check-expected.tmp" >/dev/null 2>&1; then
  rm "$USB/.park-check-expected.tmp" 2>/dev/null
  fail "receiver.conf does not hold video.require_park=false after writing"
fi
rm "$USB/.park-check-expected.tmp" 2>/dev/null
say "wrote $CONF: video.require_park=false"
am force-stop "$PKG" >> "$LOG" 2>&1
am start -n "$COMPONENT" >> "$LOG" 2>&1 || say "restart failed: the check is off from ParkCast's next start"
say "park check off end: parking check is OFF until park-check-on runs"
toast "Park check OFF: testing only, keep the car parked"
sync
exit 0
