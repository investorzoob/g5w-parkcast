# Unit ID probe run: record a new head unit's build and model

How the owner runs `tools/unit-probes/unit-id-probe` on a head unit ParkCast doesn't support yet, such as a Kia
Stinger (OD-208). The S3 receiver, its install zip and its stick scripts only accept the 260206 EV6 (OD-47,
OD-51, OD-172). This probe records the values they check, so the unit can be added. It is read-only: it calls no
stock service, changes nothing on the unit and takes under a minute.

## What you need

- A head unit with NEMESIS installed.
- A FAT32 USB stick.

## Stick layout

```text
NEMESIS.data                       a copy of tools/unit-id-probe/NEMESIS.data
tools/unit-id-probe/               unit_id_probe.sh, NEMESIS.data, README.txt
```

## Steps

1. Copy `tools/unit-probes/unit-id-probe/` from the repository to the stick as `tools/unit-id-probe/`, and copy its
   `NEMESIS.data` to the stick's root.
2. Start the car (parked) and wait for the head unit to finish starting. Leave wireless CarPlay disconnected.
3. Insert the stick and tap Yes. Wait for the toast "Unit ID probe done", then remove the stick.
4. On a PC, open `NEMESIS-diag/unit-id-probe/summary.txt`. It lists `ro.build.product`,
   `ro.build.version.incremental`, the model folder (`ro.mobis.onebindir`), the Android level, and whether the
   Park service, the `OMX.TCC.avcdec` decoder and `mdnsd` are there.

`probe.log` ends with `unit id probe end` when the run finished. If it says `Android is not up`, wait a minute and
run it again. The output stays off git: it can hold network addresses. Share `summary.txt` and `build-props.txt`
to have the unit added.
