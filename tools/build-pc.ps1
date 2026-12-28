<#
.SYNOPSIS
  Sets up a Windows PC and builds ParkCast's NEMESIS stick files (OD-210).

.DESCRIPTION
  One run, from a clone of this repository, in Windows PowerShell 5.1 or PowerShell 7:

    powershell -ExecutionPolicy Bypass -File tools\build-pc.ps1

  1. Checks for Python 3.8+, a JDK 17 and MSYS2's Perl, and offers to install each one that's missing with
     winget (you answer y or n; winget shows its own agreements).
  2. Installs the Android command-line tools into C:\Android, then runs Google's sdkmanager, which shows you
     the Android SDK licenses to read and accept yourself, and installs the pinned packages: platform 34,
     build-tools 34.0.0, NDK 25.2.9519653 (r25c) and CMake 3.22.1 (docs/design/S3_RECEIVER.md).
  3. Makes a release signing key at %USERPROFILE%\.parkcast\parkcast-release.jks if there isn't one, asking you
     for its password, and writes the git-ignored local.properties (AIR-047, OD-188).
  4. Builds the signed APK with .\gradlew.bat :receiver:app:assembleRelease (native prep runs first), then the
     airplay.receiver install zip with tools\airplay_s3\zipbuild.py (AIR-078(c)).
  5. Lays out a stick folder (see docs/procedures/PC_BUILD.md) and copies a summary to the clipboard.

  It never accepts a license for you and never writes to the head unit. Re-running it skips what's already done.

.PARAMETER RawDiag
  Build the -rawdiag version (raw UxPlay log on, OD-198). Its stick tool, parkcast-diag, only runs on the
  260206 EV6 for now, so the normal build is the default.

.PARAMETER SdkRoot
  Where the Android SDK goes. Default C:\Android.
#>
[CmdletBinding()]
param(
    [switch]$RawDiag,
    [string]$SdkRoot = 'C:\Android'
)

$ErrorActionPreference = 'Stop'
$Repo = Split-Path -Parent $PSScriptRoot
$Summary = New-Object System.Collections.Generic.List[string]

$CmdlineToolsUrl = 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip'
$SdkPackages = [ordered]@{
    'platforms;android-34' = 'platforms\android-34'
    'build-tools;34.0.0'   = 'build-tools\34.0.0'
    'ndk;25.2.9519653'     = 'ndk\25.2.9519653'
    'cmake;3.22.1'         = 'cmake\3.22.1'
}
$KeyDir = Join-Path $env:USERPROFILE '.parkcast'
$KeyStore = Join-Path $KeyDir 'parkcast-release.jks'
$KeyAlias = 'parkcast'
$MsysPerl = 'C:\msys64\usr\bin\perl.exe'

function Say([string]$Text) {
    Write-Host $Text
    $Summary.Add($Text)
}

function Finish([bool]$Ok) {
    if ($Ok) { Say 'parkcast build-pc: OK' } else { Say 'parkcast build-pc: FAILED' }
    try {
        ($Summary -join "`r`n") | Set-Clipboard
        Write-Host 'The summary above is on your clipboard.'
    } catch {
        Write-Host 'Could not copy the summary to the clipboard.'
    }
    if ($Ok) { exit 0 } else { exit 1 }
}

function Fail([string]$Text) {
    Say "ERROR: $Text"
    Finish $false
}

function Ask([string]$Question) {
    $answer = Read-Host "$Question [y/N]"
    return ($answer -match '^(y|yes)$')
}

function Install-WithWinget([string]$Id, [string]$What) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Fail "$What is missing and winget isn't available. Install $What yourself, then run this again."
    }
    if (-not (Ask "$What is missing. Install it now with winget ($Id)?")) {
        Fail "$What is needed. Install it, then run this again."
    }
    & winget install --id $Id --exact --source winget
    if ($LASTEXITCODE -ne 0) { Fail "winget could not install $Id (exit $LASTEXITCODE)." }
    Say "installed $What with winget ($Id)"
}

function Find-Python {
    $candidates = @()
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) {
        try {
            $exe = (& $py.Source -3 -c 'import sys; print(sys.executable)' 2>$null)
            if ($LASTEXITCODE -eq 0 -and $exe) { $candidates += $exe.Trim() }
        } catch { }
    }
    $onPath = Get-Command python -ErrorAction SilentlyContinue
    if ($onPath -and $onPath.Source -notlike '*WindowsApps*') { $candidates += $onPath.Source }
    $candidates += Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | ForEach-Object { $_.FullName }
    foreach ($c in $candidates) {
        try {
            $ok = (& $c -c 'import sys; print(sys.version_info >= (3, 8))' 2>$null)
            if ($LASTEXITCODE -eq 0 -and $ok -and $ok.Trim() -eq 'True') { return $c }
        } catch { }
    }
    return $null
}

function Find-Jdk17 {
    $homes = @()
    if ($env:JAVA_HOME) { $homes += $env:JAVA_HOME }
    foreach ($root in @('C:\Program Files\Microsoft', 'C:\Program Files\Eclipse Adoptium', 'C:\Program Files\Java')) {
        $homes += Get-ChildItem "$root\jdk-17*" -Directory -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending | ForEach-Object { $_.FullName }
    }
    foreach ($h in $homes) {
        $release = Join-Path $h 'release'
        if ((Test-Path (Join-Path $h 'bin\keytool.exe')) -and (Test-Path $release)) {
            if ((Get-Content $release -Raw) -match 'JAVA_VERSION="17') { return $h }
        }
    }
    return $null
}

# Properties files treat a backslash as an escape, so paths are written with forward slashes and any
# backslash in a value is doubled.
function PropValue([string]$Value) {
    return $Value.Replace('\', '\\')
}

function Set-LocalProperties([hashtable]$Values) {
    $path = Join-Path $Repo 'local.properties'
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path $path) {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            $key = ($line -split '=', 2)[0].Trim()
            if (-not $Values.ContainsKey($key)) { $lines.Add($line) }
        }
    }
    foreach ($k in $Values.Keys) { $lines.Add("$k=$($Values[$k])") }
    [IO.File]::WriteAllText($path, (($lines -join "`n") + "`n"))
}

function Get-LocalProperty([string]$Key) {
    $path = Join-Path $Repo 'local.properties'
    if (-not (Test-Path $path)) { return $null }
    foreach ($line in [IO.File]::ReadAllLines($path)) {
        $parts = $line -split '=', 2
        if ($parts.Count -eq 2 -and $parts[0].Trim() -eq $Key) { return $parts[1] }
    }
    return $null
}

function Read-Password([string]$Prompt) {
    $secure = Read-Host $Prompt -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

# Head-unit scripts must be LF only (AGENTS.md): copy bytes as they are, and refuse a file with a CR.
function Copy-UnitFile([string]$From, [string]$To) {
    $bytes = [IO.File]::ReadAllBytes($From)
    if ($bytes -contains 13) { Fail "$From has Windows line endings; re-clone the repository (it is LF only)." }
    [IO.File]::WriteAllBytes($To, $bytes)
}

function Write-UnitText([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"))
}

Say "parkcast build-pc $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Install-WithWinget 'Git.Git' 'Git'
    $env:Path = "C:\Program Files\Git\cmd;$env:Path"
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Fail 'Git was installed but not found; open a new PowerShell window and run this again.' }
}
Say "repository: $Repo (commit $((& git -C $Repo rev-parse --short HEAD 2>$null)))"
if (-not (Test-Path (Join-Path $Repo 'gradlew.bat'))) { Fail "run this from a clone of g5w-parkcast (gradlew.bat not found in $Repo)" }

# 1. Python, JDK 17, MSYS2 Perl ---------------------------------------------------------------------------
$Python = Find-Python
if (-not $Python) {
    Install-WithWinget 'Python.Python.3.12' 'Python 3'
    $Python = Find-Python
    if (-not $Python) { Fail 'Python 3 was installed but not found; open a new PowerShell window and run this again.' }
}
Say "python: $Python"

$JavaHome = Find-Jdk17
if (-not $JavaHome) {
    Install-WithWinget 'Microsoft.OpenJDK.17' 'a JDK 17'
    $JavaHome = Find-Jdk17
    if (-not $JavaHome) { Fail 'JDK 17 was installed but not found; open a new PowerShell window and run this again.' }
}
$env:JAVA_HOME = $JavaHome
$env:Path = "$JavaHome\bin;$env:Path"
Say "jdk 17: $JavaHome"

if (-not (Test-Path 'C:\msys64\usr\bin\bash.exe')) {
    Install-WithWinget 'MSYS2.MSYS2' 'MSYS2'
}
if (-not (Test-Path $MsysPerl)) {
    if (-not (Ask "MSYS2 has no Perl yet. Install MSYS2's perl and make packages with pacman?")) {
        Fail "OpenSSL's build needs MSYS2's Perl at $MsysPerl."
    }
    # A fresh MSYS2 has no pacman keyring yet, and winget installs it with admin rights, so the keyring
    # set-up and the install run in one elevated bash (Windows shows its own UAC prompt).
    $pacman = 'pacman-key --init && pacman-key --populate msys2 && pacman -Sy --needed --noconfirm perl make'
    Write-Host 'Windows will ask for admin rights to set up MSYS2''s package keys and install Perl.'
    $p = Start-Process -FilePath 'C:\msys64\usr\bin\bash.exe' -ArgumentList @('-lc', "`"$pacman`"") -Verb RunAs -Wait -PassThru
    if ($p.ExitCode -ne 0 -or -not (Test-Path $MsysPerl)) {
        Fail "pacman could not install perl (exit $($p.ExitCode)). In an admin PowerShell run: C:\msys64\usr\bin\bash.exe -lc `"$pacman`""
    }
}
Say "perl: $MsysPerl"

# 2. Android SDK -------------------------------------------------------------------------------------------
$SdkManager = Join-Path $SdkRoot 'cmdline-tools\latest\bin\sdkmanager.bat'
if (-not (Test-Path $SdkManager)) {
    Say "downloading the Android command-line tools from Google into $SdkRoot"
    New-Item -ItemType Directory -Force -Path (Join-Path $SdkRoot 'cmdline-tools') | Out-Null
    $zip = Join-Path $env:TEMP 'parkcast-cmdline-tools.zip'
    $tmp = Join-Path $env:TEMP 'parkcast-cmdline-tools'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $CmdlineToolsUrl -OutFile $zip -UseBasicParsing
    if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
    Expand-Archive -Path $zip -DestinationPath $tmp
    Move-Item (Join-Path $tmp 'cmdline-tools') (Join-Path $SdkRoot 'cmdline-tools\latest')
    Remove-Item -Force $zip
    Remove-Item -Recurse -Force $tmp
}
$missing = @()
foreach ($p in $SdkPackages.Keys) {
    if (-not (Test-Path (Join-Path $SdkRoot $SdkPackages[$p]))) { $missing += $p }
}
if ($missing.Count -gt 0) {
    Write-Host ''
    Write-Host 'Google''s sdkmanager now shows the Android SDK licenses. Read each one and answer y to accept it,'
    Write-Host 'or n to stop. Nothing is installed until you accept.'
    & $SdkManager "--sdk_root=$SdkRoot" --licenses
    & $SdkManager "--sdk_root=$SdkRoot" @missing
    if ($LASTEXITCODE -ne 0) { Fail "sdkmanager could not install: $($missing -join ', ')" }
    foreach ($p in $missing) {
        if (-not (Test-Path (Join-Path $SdkRoot $SdkPackages[$p]))) { Fail "sdkmanager did not install $p (was its license accepted?)" }
    }
}
Say "android sdk: $SdkRoot ($($SdkPackages.Keys -join ', '))"

# 3. Signing key and local.properties ----------------------------------------------------------------------
$password = Get-LocalProperty 'parkcast.keystore.password'
if (-not (Test-Path $KeyStore)) {
    Write-Host ''
    Write-Host "Making ParkCast's signing key at $KeyStore. Keep this file: later builds must be signed with it"
    Write-Host 'to install as updates. Its password is stored in local.properties, which git ignores.'
    do {
        $password = Read-Password 'New key password (6 or more characters)'
        $again = Read-Password 'Same password again'
    } while ($password.Length -lt 6 -or $password -ne $again)
    New-Item -ItemType Directory -Force -Path $KeyDir | Out-Null
    $env:PARKCAST_KEY_PW = $password
    try {
        & (Join-Path $JavaHome 'bin\keytool.exe') -genkeypair -keystore $KeyStore -storetype PKCS12 -alias $KeyAlias `
            -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=ParkCast test build' `
            -storepass:env PARKCAST_KEY_PW -keypass:env PARKCAST_KEY_PW
        if ($LASTEXITCODE -ne 0) { Fail 'keytool could not make the signing key.' }
    } finally {
        Remove-Item Env:PARKCAST_KEY_PW -ErrorAction SilentlyContinue
    }
    Say "signing key: made $KeyStore"
} else {
    if (-not $password) { $password = Read-Password "Password for the existing key $KeyStore" }
    Say "signing key: $KeyStore"
}
Set-LocalProperties @{
    'sdk.dir'                    = $SdkRoot.Replace('\', '/')
    'parkcast.python'            = $Python.Replace('\', '/')
    'parkcast.keystore'          = $KeyStore.Replace('\', '/')
    'parkcast.keystore.password' = (PropValue $password)
    'parkcast.key.alias'         = $KeyAlias
    'parkcast.key.password'      = (PropValue $password)
}
Say 'local.properties: written (git-ignored)'

# 4. Build the APK and the install zip ---------------------------------------------------------------------
$raw = 'false'
if ($RawDiag) { $raw = 'true' }
Say "building :receiver:app:assembleRelease (rawDiagnostics=$raw); the first build downloads Gradle and the sources"
Push-Location $Repo
try {
    & .\gradlew.bat --console=plain ':receiver:app:assembleRelease' "-Pparkcast.rawDiagnostics=$raw"
    $gradleExit = $LASTEXITCODE
} finally { Pop-Location }
if ($gradleExit -ne 0) { Fail "the Gradle build failed (exit $gradleExit); the reason is in the lines above." }

$apk = Get-ChildItem (Join-Path $Repo 'receiver\app\build\outputs\apk\release') -Filter '*.apk' -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notlike '*unsigned*' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $apk) { Fail 'the build finished but no signed APK was found under receiver\app\build\outputs\apk\release.' }
Say "apk: $($apk.FullName) sha256=$((Get-FileHash $apk.FullName -Algorithm SHA256).Hash.ToLower())"

$Stick = Join-Path $env:USERPROFILE ("parkcast-stick-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force -Path $Stick | Out-Null
$zipOut = Join-Path $Stick 'airplay.receiver.zip'
Push-Location (Join-Path $Repo 'tools')
try {
    & $Python -m airplay_s3.zipbuild --apk $apk.FullName -o $zipOut
    $zipExit = $LASTEXITCODE
} finally { Pop-Location }
if ($zipExit -ne 0) { Fail 'zipbuild refused the install zip; its findings are in the lines above.' }
Say "install zip: $zipOut"

# 5. The stick folder -------------------------------------------------------------------------------------
New-Item -ItemType Directory -Force -Path (Join-Path $Stick 'packages') | Out-Null
Copy-Item $zipOut (Join-Path $Stick 'packages\airplay.receiver.zip')

$stickTools = @(
    @{ Dir = 'parkcast-install'; Script = 'install-receiver.sh'; From = 'tools\airplay_s3\stick\install-receiver.sh' },
    @{ Dir = 'parkcast-logs';    Script = 'copy-logs.sh';        From = 'tools\airplay_s3\stick\copy-logs.sh' }
)
if ($RawDiag) {
    $stickTools += @{ Dir = 'parkcast-diag'; Script = 'parkcast-diag.sh'; From = 'tools\airplay_s3\stick\parkcast-diag.sh' }
}
foreach ($t in $stickTools) {
    $dir = Join-Path $Stick "tools\$($t.Dir)"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Copy-UnitFile (Join-Path $Repo $t.From) (Join-Path $dir $t.Script)
    Write-UnitText (Join-Path $dir 'NEMESIS.data') "[nemesis]`nversion=1.0`ntype=execute`npath=tools/$($t.Dir)/$($t.Script)`n"
}
foreach ($pair in @(@('unit-probes', 'unit-id-probe'), @('unit-tools', 'park-check-off'), @('unit-tools', 'park-check-on'))) {
    $src = Join-Path $Repo "tools\$($pair[0])\$($pair[1])"
    $dir = Join-Path $Stick "tools\$($pair[1])"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Get-ChildItem $src -File | ForEach-Object { Copy-UnitFile $_.FullName (Join-Path $dir $_.Name) }
}

$block = @"
[package.N]
path=packages/airplay.receiver.zip
name=ParkCast AirPlay receiver (test)
short-desc=AirPlay mirroring, test build. Use parked only.
published=$(Get-Date -Format 'yyyy-MM-dd')
"@
Write-UnitText (Join-Path $Stick 'add-to-your-nemesis-list.txt') @"
To offer ParkCast in NEMESIS Manager's USB package list, copy packages\airplay.receiver.zip into your stick's
packages folder and add this block to your list NEMESIS.data, with N as the next free number:

$block

ParkCast has no app icon. After installing it from the list, run tools\park-check-off: it turns the
parking check off for testing, makes ParkCast's log folder and opens ParkCast (docs/procedures/PC_BUILD.md).
"@

Say "stick folder: $Stick"
Say 'stick: copy the folder''s contents to the USB stick''s root, next to your packages folder; your own NEMESIS.data is untouched'
Finish $true
