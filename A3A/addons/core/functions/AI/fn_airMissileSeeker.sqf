/*
Author: Antistasi Ultimate
    Classifies a missile's seeker from its ammo config, so the defeat rules and the pilot's warning can
    tell a radar missile (beam it, with countermeasures) from a heat seeker (flare it up close).
    Result is cached per ammo class.

    Reads the sensor components first (vanilla, RHS, CUP and most current mods), then falls back to the
    older weaponLockSystem / airLock entries. A missile with no air-to-air guidance at all is "OTHER":
    countermeasures do nothing to it, terrain and energy still do.

Arguments:
    0: <STRING> CfgAmmo class name

Return Value:
    <STRING> "RADAR", "IR" or "OTHER"

Scope: Any
Environment: Any
Public: No

Example:
    ["ammo_Missile_AMRAAM_D"] call A3A_fnc_airMissileSeeker;   // "RADAR"
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params [["_ammo", "", [""]]];

if (isNil "A3U_missileSeekerCache") then { A3U_missileSeekerCache = createHashMap };
private _cached = A3U_missileSeekerCache get _ammo;
if (!isNil "_cached") exitWith { _cached };

private _cfg = configFile >> "CfgAmmo" >> _ammo;
private _sensors = ("true" configClasses (_cfg >> "Components" >> "SensorsManagerComponent" >> "Components")) apply {
    toLower (getText (_x >> "componentType"))
};

private _seeker = "OTHER";
if (_sensors isNotEqualTo []) then {
    // Passive radar is an anti-radiation seeker and never hunts aircraft; only an active radar counts.
    if (_sensors findIf { "activeradar" in _x } != -1) then { _seeker = "RADAR" } else {
        if (_sensors findIf { "irsensor" in _x } != -1) then { _seeker = "IR" };
    };
};
if (_seeker == "OTHER") then {
    // Pre-sensor configs: weaponLockSystem is a bit field, 2 = infrared, 8 = radar.
    private _lock = getNumber (_cfg >> "weaponLockSystem");
    if ((floor (_lock / 8)) mod 2 == 1) then { _seeker = "RADAR" } else {
        if ((floor (_lock / 2)) mod 2 == 1 || { getNumber (_cfg >> "airLock") > 0 }) then { _seeker = "IR" };
    };
};

A3U_missileSeekerCache set [_ammo, _seeker];
_seeker
