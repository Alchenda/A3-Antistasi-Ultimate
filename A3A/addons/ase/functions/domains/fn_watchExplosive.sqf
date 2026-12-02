#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_watchExplosive
    Runs on the vehicle's owner. Adds a "Dammaged" handler (it only observes and returns nothing, so
    the upstream HandleDamage overrides are untouched) that tags the vehicle A3U_ASE_explosive,
    once, when the damaging projectile is a mine, IED or demolition charge (CfgAmmo simulation
    shotMine / shotDirectionalBomb / shotBoundingMine). The server's kill pass reads the tag.

    Params: 0 _veh <OBJECT>
*/

params ["_veh"];
if (isNull _veh || { !local _veh } || { _veh getVariable ["A3U_ASE_watchExplosive", false] }) exitWith {};
_veh setVariable ["A3U_ASE_watchExplosive", true];

_veh addEventHandler ["Dammaged", {
    params ["_veh", "", "", "", "", "", ["_proj", objNull]];
    if (isNull _proj || { _veh getVariable ["A3U_ASE_explosive", false] }) exitWith {};
    private _sim = getText (configFile >> "CfgAmmo" >> typeOf _proj >> "simulation");
    if (_sim in ["shotMine", "shotDirectionalBomb", "shotBoundingMine"]) then {
        _veh setVariable ["A3U_ASE_explosive", true, true];
        _veh removeEventHandler [_thisEvent, _thisEventHandler];
    };
}];
