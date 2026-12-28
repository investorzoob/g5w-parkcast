# Building ParkCast on a Windows PC

How the owner builds ParkCast's stick files on their own Windows PC with `tools/build-pc.ps1` (OD-210). The script
sets up what the build needs, builds the signed APK and the `airplay.receiver` install zip, and lays out a folder
to copy to the USB stick.

## Run it

1. Clone the repository (Git for Windows), for example into `C:\src`:
   `git clone https://github.com/investorzoob/g5w-parkcast C:\src\g5w-parkcast`
2. Open PowerShell in that folder and run:
   `powershell -ExecutionPolicy Bypass -File tools\build-pc.ps1`
3. Answer its questions:
   - For anything missing (Python 3, a JDK 17, MSYS2 and its Perl), it asks before installing it with winget.
     A new MSYS2 needs its package keys set up before pacman can install Perl, so that step runs with admin
     rights and Windows shows a UAC prompt for it.
   - Google's `sdkmanager` shows the Android SDK licenses. Read and accept them yourself; the script never
     accepts them for you. It then installs platform 34, build-tools 34.0.0, NDK r25c (25.2.9519653) and
     CMake 3.22.1 into `C:\Android`.
   - The first run makes a signing key, `%USERPROFILE%\.parkcast\parkcast-release.jks`, and asks for its
     password. Keep that file: an update must be signed with the same key. The password goes in the
     git-ignored `local.properties` (AIR-047, OD-188).
4. The first build downloads Gradle, OpenSSL, libplist and UxPlay, and takes a while. When it ends, the summary
   (paths, APK checksum, OK or FAILED) is on the clipboard.

`-RawDiag` builds the `-rawdiag` version instead (OD-198). Its stick tool, `parkcast-diag`, only runs on the
260206 EV6 for now, so the normal build is the default.

## The stick folder

The script writes `%USERPROFILE%\parkcast-stick-<date>-<time>\`. Copy its contents to the stick's root; it has no
root `NEMESIS.data`, so a stick's own list file stays as it is.

```text
airplay.receiver.zip            the install zip, read by tools/parkcast-install
packages/airplay.receiver.zip   the same zip, for a NEMESIS type=list stick
add-to-your-nemesis-list.txt    the [package.N] block for that list
tools/parkcast-install/         install-receiver.sh and its NEMESIS.data
tools/parkcast-logs/            copy-logs.sh and its NEMESIS.data
tools/unit-id-probe/            the read-only probe (UNIT_ID_PROBE_RUN.md)
tools/park-check-off/, tools/park-check-on/   the parking check switch (PARK_CHECK_TESTING.md)
```

The head unit only reads the stick's root `NEMESIS.data`. A `type=list` file there feeds NEMESIS Manager's USB
package list; a `type=execute` file runs one tool after you tap Yes. To run a tool from a stick that holds a list:
rename the list file (for example to `NEMESIS-list.data`), copy the tool's `NEMESIS.data` to the root, insert and
tap Yes, then rename the list back. The probe and park check tools delete their own root copy when they start.

Installing ParkCast from the list works too, but skips the install script's log-folder step (AIR-078(e)) and
doesn't open it, since ParkCast has no app icon. Run `tools/park-check-off` afterwards: it makes the log folder and
opens ParkCast (OD-211). `tools/parkcast-install` does both itself (`S3_FIRST_UNIT_RUN.md`). Either way, NEMESIS warns that the package is made for another unit on anything but
the 260206 EV6 (OD-165).
