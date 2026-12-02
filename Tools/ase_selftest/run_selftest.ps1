<#
    ASE runtime self-test (dev tool, never shipped).

    Packs the CURRENT A3A\addons source into a throw-away @A3A-selftest mod and
    Tools\ase_selftest\src into @asetest (both under %TEMP%\ase_selftest, unsigned), starts a
    local dedicated server with CBA + those two mods (-autoInit, BattlEye off), waits for the
    "[ASETEST] DONE" line, prints the PASS/FAIL lines and any script errors, then stops the server.

    The test runs while the server sits at the Antistasi setup screen ("adminwait"), after zones
    are initialised. It exercises ASE init, regions, the save -> load round trip through the real
    GAME_SAVE / GAME_LOAD handlers (incl. compileFinal and missionProfileNamespace), every
    migration branch, master-off passthrough, the event bus and the debug dump. It never writes
    a campaign save.

    It never reads or writes build\ or the @A3A-Plus junction, so it is safe to run while an
    Arma 3 client is using the built mod (the client locks those PBOs and buildAddons.ps1 then
    fails to replace them).
    Usage:  .\run_selftest.ps1 [-ArmaDir ...] [-CbaDir ...]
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
$a3aDir = Join-Path $work "@A3A-selftest\addons"
$profileDir = Join-Path $work "profile"
New-Item -ItemType Directory -Force $modDir, $a3aDir, $profileDir | Out-Null
Remove-Item (Join-Path $profileDir "*.rpt") -Force -ErrorAction SilentlyContinue

$hemtt = Join-Path $root "..\Builder\hemtt.exe"
foreach ($addon in Get-ChildItem (Join-Path $root "..\..\A3A\addons") -Directory) {
    & $hemtt armake pack -f $addon.FullName (Join-Path $a3aDir "$($addon.Name).pbo")
    if ($LASTEXITCODE -ne 0) { throw "packing $($addon.Name) failed" }
}
& $hemtt armake pack -f (Join-Path $root "src") (Join-Path $modDir "asetest_main.pbo")
if ($LASTEXITCODE -ne 0) { throw "packing the self-test addon failed" }

# The ase_llm extension, if built (extensions\ase_llm: cargo build --release), in its test mode:
# models "ase-test/..." answer locally, so no network and no key are involved. Any real key in
# this shell is hidden from the test server.
$dll = Join-Path $root "..\..\extensions\ase_llm\target\release\ase_llm.dll"
$dllDest = Join-Path $work "@A3A-selftest\ase_llm_x64.dll"
Remove-Item $dllDest -Force -ErrorAction SilentlyContinue
if (Test-Path $dll) { Copy-Item $dll $dllDest -Force }
$env:ASE_LLM_TEST = "1"
$env:ASE_LLM_CONFIG = Join-Path $work "no-such-ase_llm.toml"
Remove-Item Env:ASE_OPENROUTER_API_KEY -ErrorAction SilentlyContinue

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
    "`"-mod=$CbaDir;$(Join-Path $work '@A3A-selftest');$(Join-Path $work '@asetest')`"", "-noSound", "-autoInit")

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
