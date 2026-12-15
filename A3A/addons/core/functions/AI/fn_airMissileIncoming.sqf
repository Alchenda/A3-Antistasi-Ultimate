/*
Author: Antistasi Ultimate
    Server-side entry point for "a missile has been fired at this friendly aircraft". Starts exactly one
    A3A_fnc_airMissileTrack per missile, however many machines report the same launch.

    Called from the IncomingMissile handler (A3A_fnc_airDefenceInit, any machine) and from the
    countermeasure sweep (A3A_fnc_airCMDeployed). If the report carries no missile object (older game
    build, or the reference did not survive the network) the missile is looked up near the shooter.

Arguments:
    0: <OBJECT> The aircraft being shot at
    1: <OBJECT> The missile (may be null)
    2: <STRING> Its ammo class
    3: <OBJECT> The vehicle that fired it (may be null)

Return Value:
    <BOOL> true if a new tracker was started

Scope: Server
Environment: Any
Public: No

Example:
    [_veh, _missile, _ammo, _firedBy] remoteExecCall ["A3A_fnc_airMissileIncoming", 2];
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params [["_veh", objNull, [objNull]], ["_missile", objNull, [objNull]], ["_ammo", "", [""]], ["_shooter", objNull, [objNull]]];

if (!isServer) exitWith { false };
if (!alive _veh) exitWith { false };

private _tracked = (_veh getVariable ["A3U_trackedMissiles", []]) select { alive _x };

if (isNull _missile && { !isNull _shooter }) then {
    // The launch has only just happened, so the missile is still close to its launcher.
    private _near = (nearestObjects [_shooter, ["MissileBase"], 600]) select {
        !(_x in _tracked) && { (missileTarget _x) isEqualTo _veh || { typeOf _x == _ammo } }
    };
    if (_near isNotEqualTo []) then { _missile = _near select 0 };
};
if (isNull _missile) exitWith { false };
// Unguided rockets also raise the warning when an AI aims them at an aircraft: nothing to defeat.
if !(_missile isKindOf "MissileBase") exitWith { false };
if (_missile in _tracked) exitWith { false };
if (_ammo == "") then { _ammo = typeOf _missile };

_tracked pushBack _missile;
_veh setVariable ["A3U_trackedMissiles", _tracked];
[_veh, _missile, _ammo, _shooter] spawn A3A_fnc_airMissileTrack;
true
