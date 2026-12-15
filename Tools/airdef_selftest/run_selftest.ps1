<#
    Air missile defence runtime self-test (dev tool, never shipped).

    Runs Tools\airdef_selftest\src on the tactical brain's test server (Tools\tacai_selftest\run_selftest.ps1
    -TestSrc): the CURRENT A3A\addons source is packed into a throw-away mod under %TEMP%\tacai_selftest and a
    local dedicated server runs the test at the Antistasi setup screen. It shares that runner's port and work
    folder, so do not run the two at the same time.

    The test drives the missile-defeat rules with made-up vectors, classifies vanilla missile seekers, then
    flies real AI jets: one fires a real missile at the other, with the defence off (control), with the
    ground-clutter rule forced on, and through the countermeasure sweep. It then checks the enemy fighter's
    weapons discipline (fn_asfFireControl): the radar lock with made-up numbers, and real jets for the load
    by war tier, lock before a radar shot, the gap between shots, heat seekers only at close range, no radar
    shot at a helicopter, and the off switch. Last it checks the fighter's fight (fn_asfFight): the decisions
    with made-up numbers, and real jets for a whole fight (long shot, merge, running out, coming back, out
    of time), losing the fighter (search, found again, given up), breaking off when damaged, the kill, and
    going home out of missiles. It cannot test what needs a player: the crew display and
    steering a missile owned by another machine.

    Usage:  .\run_selftest.ps1 [-All] [-TimeoutSec 1500]   (about 11 minutes)
#>
param(
    [switch]$All,
    [int]$TimeoutSec = 1500
)
& (Join-Path $PSScriptRoot "..\tacai_selftest\run_selftest.ps1") -TestSrc (Join-Path $PSScriptRoot "src") -TimeoutSec $TimeoutSec -All:$All
