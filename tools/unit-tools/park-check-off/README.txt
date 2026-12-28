park-check-off - TESTING ONLY, KEEP THE CAR PARKED. Turns ParkCast's parking check off, so video shows in any
gear and on a firmware build the gate doesn't support yet (such as a Stinger's). Writes one file,
/data/nemesis/apps/airplay.receiver/config/receiver.conf, holding video.require_park=false, makes ParkCast's
log folder if it's missing (an install from a NEMESIS package list leaves it out), then restarts ParkCast,
which also opens it. Undo with park-check-on. Reinstalling ParkCast may remove the file; run this again afterwards.
NEEDS: ParkCast installed.
RUN: copy this folder's NEMESIS.data to the drive root, insert, tap Yes, wait for "Park check OFF".
Log: park-check-off.log on the stick.
