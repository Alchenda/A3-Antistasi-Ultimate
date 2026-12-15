/*
Author: Antistasi Ultimate
    Snapshot of the missile-defence tunables (A3U_missile* in fn_initVarUltimate.sqf) as one array, in the
    order A3A_fnc_airMissileEval destructures it. Read once per tracked missile so the per-tick rule
    evaluation does no missionNamespace lookups.

Arguments:
    <NIL>

Return Value:
    <ARRAY> [cmWindow, minDefeatDist, notchAngle, notchMinSpeed, notchTime, flareAngle, flareMaxDist,
             flareTime, progressDecay, maskTime, deckAlt, deckTime, outrunGrace, outrunClosing,
             outrunTime, maxFlight]

Scope: Any
Environment: Any
Public: No

Example:
    private _cfg = call A3A_fnc_airMissileCfg;
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

[
    missionNamespace getVariable ["A3U_missileCMWindow", 2.5],
    missionNamespace getVariable ["A3U_missileMinDefeatDist", 150],
    missionNamespace getVariable ["A3U_missileNotchAngle", 25],
    missionNamespace getVariable ["A3U_missileNotchMinSpeed", 30],
    missionNamespace getVariable ["A3U_missileNotchTime", 1.5],
    missionNamespace getVariable ["A3U_missileFlareAngle", 55],
    missionNamespace getVariable ["A3U_missileFlareMaxDist", 2000],
    missionNamespace getVariable ["A3U_missileFlareTime", 0.6],
    missionNamespace getVariable ["A3U_missileProgressDecay", 3],
    missionNamespace getVariable ["A3U_missileMaskTime", 1],
    missionNamespace getVariable ["A3U_airJetLockBreakAlt", 70],
    missionNamespace getVariable ["A3U_missileDeckTime", 1.5],
    missionNamespace getVariable ["A3U_missileOutrunGrace", 4],
    missionNamespace getVariable ["A3U_missileOutrunClosing", 20],
    missionNamespace getVariable ["A3U_missileOutrunTime", 2],
    missionNamespace getVariable ["A3U_missileMaxFlight", 35]
]
