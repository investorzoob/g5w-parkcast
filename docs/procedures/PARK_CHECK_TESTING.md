# Parking check off for testing

How the owner turns ParkCast's parking check off for a test, and back on afterwards (OD-209). With the check off,
the gate never blocks video: not for the gear, and not for a firmware build it doesn't support yet, such as a
Stinger's (AIR-021(a)). **Testing only, with the car parked.** Video then also shows while driving.

The switch is the one the receiver already reads at every start: `video.require_park=false` in
`/data/nemesis/apps/airplay.receiver/config/receiver.conf` (AIR-023, AIR-063). A missing file means the check is on.
The gate's code is unchanged.

## Turn it off

1. Install ParkCast first: the tool stops if `/data/nemesis/apps/airplay.receiver/` is missing.
2. Copy `tools/unit-tools/park-check-off/` to the stick as `tools/park-check-off/`, and its `NEMESIS.data` to the
   stick's root.
3. Insert the stick and tap Yes. Wait for the toast "Park check OFF". The tool restarts ParkCast so the change takes
   effect, and `park-check-off.log` on the stick says what it did.
4. ParkCast's start record now reads `require_park=false`.

The tool also makes ParkCast's log folder, `/data/nemesis/logs/airplay-receiver/`, owned by the app and mode 0700,
when it's missing, as it is after an install from a NEMESIS package list (OD-211). ParkCast has no app icon, so
this tool is also how to open it after such an install.

Reinstalling ParkCast may remove the file, so run this again after an install.

## Turn it back on

Copy `tools/unit-tools/park-check-on/` to the stick as `tools/park-check-on/`, copy its `NEMESIS.data` to the root,
insert, tap Yes and wait for "Park check ON". It removes `receiver.conf` and restarts ParkCast.
`nemesis uninstall airplay.receiver` also removes the file with the rest of the app's tree (AIR-078(g)).
