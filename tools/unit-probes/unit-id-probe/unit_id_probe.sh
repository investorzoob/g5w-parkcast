#!/system/bin/sh
# unit_id_probe.sh - READ-ONLY, under a minute. Identifies a head unit that ParkCast doesn't know yet, so its
# build and model can be added: the build strings the parking gate, the install zip and the stick scripts check
# (ro.build.product, ro.build.version.incremental, the model folder), the Android level, whether the stock Park
# service and the H.264 decoder are there, and the mDNS and Wi-Fi facts S3 relies on.
# It calls no stock service and no binder transaction. It only reads: getprop, service list (names only), ps,
# netcfg, ls, and grep over codec lists. So, unlike the other probes, it has no build guard: it is written for
# units whose build isn't known yet. It never reads Wi-Fi config files and leaves serial, IMEI, MAC, VIN,
# Bluetooth and Wi-Fi properties out.
#
# RUN: head unit on, CarPlay NOT connected. Copy this folder's NEMESIS.data to the drive root, insert, tap Yes.
# Wait for "Unit ID probe done". Output: NEMESIS-diag/unit-id-probe/. Removes the root NEMESIS.data when it starts.
export PATH=/data/nemesis/bin:/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin${BUNDLE_TEST_SYS:+:$BUNDLE_TEST_SYS}
export LD_LIBRARY_PATH=/vendor/lib:/system/lib
USB=$(pwd)
P=$USB/NEMESIS-diag/unit-id-probe
SYS=${UNIT_ID_SYS:-}
mkdir -p "$P" || exit 1
L=$P/probe.log
S=$P/summary.txt
note() { echo "[$(date '+%H:%M:%S')] $1" >> "$L"; }
toast() {
    am broadcast -a com.hkmc.intent.action.TOAST -e com.hkmc.intent.extra.TOAST_MESSAGE "$1" \
        --ez com.hkmc.intent.extra.TOAST_POPUPSHOWING true >/dev/null 2>&1
}
if [ -f "$USB/NEMESIS.data" ] && cmp "$USB/NEMESIS.data" "$USB/tools/unit-id-probe/NEMESIS.data" >/dev/null 2>&1; then
    rm -f "$USB/NEMESIS.data" && note "removed root NEMESIS.data"
fi
if [ "$(getprop sys.boot_completed)" != "1" ]; then
    note "Android is not up; nothing read."
    sync
    exit 1
fi
note "unit id probe start"

# The values ParkCast checks, one per line, for the summary.
: > "$S"
for k in ro.build.product ro.build.version.incremental ro.product.device ro.product.model ro.mobis.onebindir \
         ro.build.display.id ro.build.version.release ro.build.version.sdk ro.hardware; do
    echo "$k=$(getprop $k)" >> "$S"
done

# Build, version and model properties, without anything that could identify the unit or car.
getprop | grep -i -E "build|version|product|mobis|model|firmware|\.sw\.|hardware|board|nemesis" \
    | grep -v -i -E "serial|imei|mac|vin|bt\.|bluetooth|wifi|wlan|ssid|addr" > "$P/build-props.txt" 2>&1

# Service names only; nothing is called.
service list > "$P/service-list.txt" 2>&1
MICOM=absent
while IFS= read -r _l; do
    case "$_l" in *"com.hkmc.micom.system: [com.hkmc.micom.ISystemService]"*) MICOM=present ;; esac
done < "$P/service-list.txt"
echo "park service com.hkmc.micom.system=$MICOM" >> "$S"
ls -l "$SYS/system/framework" > "$P/framework.txt" 2>&1

# Decoder, mDNS and Wi-Fi facts (the same reads as receiver-env-probe).
AVC=absent
for f in "$SYS/system/etc/media_codecs.xml" "$SYS/vendor/etc/media_codecs.xml" "$SYS/etc/media_codecs.xml"; do
    if [ -f "$f" ]; then
        echo "== $f" >> "$P/codecs.txt"
        grep -i -E "MediaCodec |avc|hevc|TCC" "$f" >> "$P/codecs.txt" 2>&1
        grep "OMX.TCC.avcdec" "$f" >/dev/null 2>&1 && AVC=present
    fi
done
echo "decoder OMX.TCC.avcdec=$AVC" >> "$S"
ps > "$P/ps-all.tmp" 2>&1
grep -E "hostapd|dnsmasq|mdnsd|wpa_supplicant|dipo|DiPO|USER " "$P/ps-all.tmp" > "$P/ps-net.txt" 2>&1
MDNSD=absent
grep "mdnsd" "$P/ps-all.tmp" >/dev/null 2>&1 && MDNSD=running
rm -f "$P/ps-all.tmp"
echo "mdnsd=$MDNSD" >> "$S"
ls -l "$SYS/system/lib/libmdnssd.so" "$SYS/system/lib/libdns_sd.so" > "$P/mdns-libs.txt" 2>&1
ls -l "$SYS/dev/socket" > "$P/dev-socket.txt" 2>&1
netcfg > "$P/netcfg.txt" 2>&1
ls -l "$SYS/data/nemesis" > "$P/nemesis-dir.txt" 2>&1
getenforce > "$P/selinux.txt" 2>&1

toast "Unit ID probe done"
note "unit id probe end"
sync
exit 0
