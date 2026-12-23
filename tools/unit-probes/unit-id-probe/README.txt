unit-id-probe - READ-ONLY, under a minute. Identifies a head unit ParkCast doesn't know yet (for example a
Stinger rather than the 260206 EV6), so its build and model can be added to the gate, the install zip and the
stick scripts. Calls no stock service and no binder transaction, so it has no build guard. Never reads Wi-Fi
config files; serial, IMEI, MAC, VIN, Bluetooth and Wi-Fi properties are left out.
NEEDS: NEMESIS installed on the head unit.
RUN: head unit on, CarPlay NOT connected. Copy this folder's NEMESIS.data to the drive root, insert, tap
Yes, wait for "Unit ID probe done". Removes the root NEMESIS.data when it starts.
Output: NEMESIS-diag/unit-id-probe/. summary.txt holds the values ParkCast checks. Never commit the output.
