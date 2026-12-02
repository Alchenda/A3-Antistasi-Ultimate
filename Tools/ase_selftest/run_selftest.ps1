<#
    ASE runtime self-test (dev tool, never shipped).

    Packs Tools\ase_selftest\src into a throw-away @asetest mod, starts a local dedicated server
    with CBA + the built @A3A-Plus + @asetest (-autoInit, BattlEye off), waits for the
    "[ASETEST] DONE" line, prints the PASS/FAIL lines and any script errors, then stops the server.

    The test runs while the server sits at the Antistasi setup screen ("adminwait"), after zones
    are initialised. It exercises ASE init, regions, the save -> load round trip through the real
    GAME_SAVE / GAME_LOAD handlers (incl. compileFinal and missionProfileNamespace), every
    migration branch, master-off passthrough, the event bus and the debug dump. It never writes
    a campaign save.

    Prereqs: run Tools\Builder\buildAddons.ps1 first; the @A3A-Plus junction from
    docs (local-build) must exist. Usage:  .\run_selftest.ps1 [-ArmaDir ...] [-CbaDir ...]
#>
param(
    [string]$ArmaDir = "C:\Program Files (x86)\Steam\steamapps\common\Arma 3",
    [string]$CbaDir = "C:\Program Files (x86)\Steam\steamapps\workshop\content\107410\450814997",
    [int]$TimeoutSec = 300
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$work = Join-Path $env:TEMP "ase_selftest"
$modDir = Join-Path $work "@asetest\addons"
$profileDir = Join-Path $work "profile"
New-Item -ItemType Directory -Force $modDir, $profileDir | Out-Null
Remove-Item (Join-Path $profileDir "*.rpt") -Force -ErrorAction SilentlyContinue

& (Join-Path $root "..\Builder\hemtt.exe") armake pack -f (Join-Path $root "src") (Join-Path $modDir "asetest_main.pbo")
if ($LASTEXITCODE -ne 0) { throw "packing the self-test addon failed" }

$cfg = Join-Path $work "server.cfg"
@'
hostname = "ase-selftest";
password = "ase-selftest-local";
passwordAdmin = "ase-selftest-admin";
maxPlayers = 1;
persistent = 1;
BattlEye = 0;
verifySignatures = 0;
class Missions { class M1 { template = "Antistasi_Altis.Altis"; difficulty = "regular"; }; };
'@ | Out-File -Encoding ascii $cfg

$server = Start-Process -FilePath (Join-Path $ArmaDir "arma3server_x64.exe") -WorkingDirectory $ArmaDir -PassThru -ArgumentList @(
    "-port=2402", "-config=$cfg", "-profiles=$profileDir", "-name=aseselftest",
    "`"-mod=$CbaDir;@A3A-Plus;$(Join-Path $work '@asetest')`"", "-noSound", "-autoInit")

try {
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    $rpt = $null
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 10
        $rpt = Get-ChildItem $profileDir -Filter *.rpt -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($rpt -and (Select-String -Path $rpt.FullName -Pattern "\[ASETEST\] DONE" -Quiet)) { break }
    }
    if (-not $rpt) { throw "no RPT produced" }
    Select-String -Path $rpt.FullName -Pattern "\[ASETEST\] (FAIL|DONE)" | ForEach-Object { $_.Line }
    "--- script errors (vanilla A3\modules_f\HC\...\hc.sqf is a known pre-existing BIS error) ---"
    Select-String -Path $rpt.FullName -Pattern "^\S+ File .*\.sqf" | ForEach-Object { $_.Line }
    "RPT: $($rpt.FullName)"
} finally {
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
}
