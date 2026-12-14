<#
    Tactical brain runtime self-test (dev tool, never shipped). See docs/TACTICAL_BRAIN.md.

    Packs the CURRENT A3A\addons source into a throw-away @A3A-selftest mod and
    Tools\tacai_selftest\src into @tactest (both under %TEMP%\tacai_selftest, unsigned), starts a
    local dedicated server with CBA + those two mods (-autoInit, BattlEye off), waits for the
    "[TACTEST] DONE" line, prints the FAIL lines, the summary and any script errors, then stops
    the server.

    The test runs while the server sits at the Antistasi setup screen ("adminwait"). It spawns
    throw-away vanilla squads next to an outpost marker and drives the real functions on the real
    engine: assessment, the decision table (fuzz off), cover / move / settle helpers, every tactic
    routine, release, eligibility, the danger reaction, the radio net and the real
    patrolLoop -> patrolCommander -> brain hand-off. It never writes a campaign save.

    It never reads or writes build\ or the @A3A-Plus junction, so it is safe to run while an
    Arma 3 client is using the built mod. It uses its own port and work folder, so it can also run
    beside Tools\ase_selftest.
    Usage:  .\run_selftest.ps1 [-ArmaDir ...] [-CbaDir ...] [-All]
#>
param(
    [string]$ArmaDir = "C:\Program Files (x86)\Steam\steamapps\common\Arma 3",
    [string]$CbaDir = "C:\Program Files (x86)\Steam\steamapps\workshop\content\107410\450814997",
    [int]$TimeoutSec = 720,
    [switch]$All,           # print every [TACTEST] line, not just failures and the summary
    [string]$TestSrc = ""   # folder of an alternative test addon (default: .\src)
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$work = Join-Path $env:TEMP "tacai_selftest"
$modDir = Join-Path $work "@tactest\addons"
$a3aDir = Join-Path $work "@A3A-selftest\addons"
$profileDir = Join-Path $work "profile"
New-Item -ItemType Directory -Force $modDir, $a3aDir, $profileDir | Out-Null
# A server stopped a moment ago can still hold its log open. Never read a log left over from an
# earlier run: wait for the old ones to go, and fail loudly if one will not.
foreach ($try in 1..20) {
    Remove-Item (Join-Path $profileDir "*.rpt") -Force -ErrorAction SilentlyContinue
    if (-not (Get-ChildItem $profileDir -Filter *.rpt -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Milliseconds 500
}
if (Get-ChildItem $profileDir -Filter *.rpt -ErrorAction SilentlyContinue) { throw "an RPT from an earlier run could not be removed from $profileDir" }

$hemtt = Join-Path $root "..\Builder\hemtt.exe"
foreach ($addon in Get-ChildItem (Join-Path $root "..\..\A3A\addons") -Directory) {
    & $hemtt armake pack -f $addon.FullName (Join-Path $a3aDir "$($addon.Name).pbo")
    if ($LASTEXITCODE -ne 0) { throw "packing $($addon.Name) failed" }
}
if (-not $TestSrc) { $TestSrc = Join-Path $root "src" }
& $hemtt armake pack -f $TestSrc (Join-Path $modDir "tactest_main.pbo")
if ($LASTEXITCODE -ne 0) { throw "packing the self-test addon failed" }

# The ASE advisor extension is not part of this test; keep it away from any real key in this shell.
$env:ASE_LLM_TEST = "1"
$env:ASE_LLM_CONFIG = Join-Path $work "no-such-ase_llm.toml"
Remove-Item Env:ASE_OPENROUTER_API_KEY -ErrorAction SilentlyContinue

$cfg = Join-Path $work "server.cfg"
@'
hostname = "tacai-selftest";
password = "tacai-selftest-local";
passwordAdmin = "tacai-selftest-admin";
maxPlayers = 1;
persistent = 1;
BattlEye = 0;
verifySignatures = 0;
class Missions { class M1 { template = "Antistasi_Altis.Altis"; difficulty = "regular"; }; };
'@ | Out-File -Encoding ascii $cfg

$server = Start-Process -FilePath (Join-Path $ArmaDir "arma3server_x64.exe") -WorkingDirectory $ArmaDir -PassThru -ArgumentList @(
    "-port=2412", "-config=$cfg", "-profiles=$profileDir", "-name=tacaiselftest",
    "`"-mod=$CbaDir;$(Join-Path $work '@A3A-selftest');$(Join-Path $work '@tactest')`"", "-noSound", "-autoInit")

try {
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    $rpt = $null
    $finished = $false
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 10
        $rpt = Get-ChildItem $profileDir -Filter *.rpt -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($rpt -and (Select-String -Path $rpt.FullName -Pattern "\[TACTEST\] DONE" -Quiet)) { $finished = $true; break }
        if ($server.HasExited) { break }
    }
    if (-not $rpt) { throw "no RPT produced" }
    $pattern = if ($All) { "\[TACTEST\]" } else { "\[TACTEST\] (FAIL|DONE)" }
    Select-String -Path $rpt.FullName -Pattern $pattern | ForEach-Object { $_.Line }
    if (-not $finished) { "!!! the test did NOT reach its DONE line (timeout, crash, or a script error stopped it)" }
    "--- script errors (vanilla A3\modules_f\HC\...\hc.sqf is a known pre-existing BIS error) ---"
    Select-String -Path $rpt.FullName -Pattern "^\S+ File .*\.sqf" | ForEach-Object { $_.Line }
    "RPT: $($rpt.FullName)"
} finally {
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
    Wait-Process -Id $server.Id -Timeout 20 -ErrorAction SilentlyContinue
}
