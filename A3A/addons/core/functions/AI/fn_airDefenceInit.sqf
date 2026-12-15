/*
Author: Antistasi Ultimate
    Attaches the friendly-aircraft missile defence handlers on THIS machine. fn_AIVEHinit runs it locally
    and sends it to every other machine, because the two events it needs are not raised in the same
    place: the launch warning is raised where the shooter is simulated, the countermeasure shot is only
    acted on where the aircraft is flown. Safe to call any number of times per aircraft.

    A3U_missileDefence_enabled = true (default): skill-based defence.
        IncomingMissile -> the server tracks that missile for its whole flight (A3A_fnc_airMissileIncoming).
        Countermeasures -> the server is told they are in the air (A3A_fnc_airCMDeployed).
    A3U_missileDefence_enabled = false: the earlier behaviour.
        IncomingMissile -> below A3U_airJetLockBreakAlt at the moment a plane fires, the decoy runs.
        Countermeasures -> each burst rolls A3U_airFlareDecoyChance; a win runs the decoy.

    Tunables: fn_initVarUltimate.sqf (A3U_missile*, A3U_air*, A3U_decoy*).

Arguments:
    0: <OBJECT> A player-side aircraft

Return Value:
    <NIL>

Scope: Any
Environment: Any
Public: No

Example:
    [_veh] remoteExecCall ["A3A_fnc_airDefenceInit", 0, _jipId];
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params [["_veh", objNull, [objNull]]];

if (isNull _veh || { !(_veh isKindOf "Air") }) exitWith {};
if (_veh getVariable ["A3U_airDefenceInit", false]) exitWith {};
_veh setVariable ["A3U_airDefenceInit", true];

// weapon|ammo -> is it a countermeasure. The Fired handler sees every gun round, so the class tests
// are done once per weapon and remembered.
if (isNil "A3U_cmClassCache") then { A3U_cmClassCache = createHashMap };

_veh addEventHandler ["IncomingMissile", {
    params ["_veh", "_ammo", "_firedBy", "_instigator", ["_missile", objNull]];

    if (missionNamespace getVariable ["A3U_missileDefence_enabled", true]) exitWith {
        if (isServer) then {
            [_veh, _missile, _ammo, _firedBy] call A3A_fnc_airMissileIncoming;
        } else {
            [_veh, _missile, _ammo, _firedBy] remoteExecCall ["A3A_fnc_airMissileIncoming", 2];
        };
    };

    // Legacy look-down defeat: only the altitude at the moment of launch counts.
    if !(isServer || { local _veh }) exitWith {};
    private _breakAlt = missionNamespace getVariable ["A3U_airJetLockBreakAlt", 70];
    if (_breakAlt > 0 && { !isNull _firedBy } && { _firedBy isKindOf "Plane" } && { (((getPosASL _veh) select 2) - ((getTerrainHeightASL (getPosASL _veh)) max 0)) < _breakAlt }) then {
        [_veh] spawn A3A_fnc_decoyIncomingMissile;
    };
}];

_veh addEventHandler ["Fired", {
    params ["_veh", "_weapon", "_muzzle", "_mode", "_ammo"];
    // One reporter per shot: the machine flying the aircraft.
    if !(local _veh) exitWith {};

    private _key = _weapon + "|" + _ammo;
    private _isCM = A3U_cmClassCache get _key;
    if (isNil "_isCM") then {
        // Launcher, ammo class or ammo name, so vanilla and modded countermeasures all count.
        private _ammoL = toLower _ammo;
        _isCM = _weapon isKindOf ["CMFlareLauncher", configFile >> "CfgWeapons"]
            || { _weapon isKindOf ["CMDispenserLauncher", configFile >> "CfgWeapons"] }
            || { _ammo isKindOf ["FlareCore", configFile >> "CfgAmmo"] }
            || { _ammo isKindOf ["ChaffCore", configFile >> "CfgAmmo"] }
            || { "flare" in _ammoL }
            || { "chaff" in _ammoL };
        A3U_cmClassCache set [_key, _isCM];
    };
    if !(_isCM) exitWith {};

    if (missionNamespace getVariable ["A3U_missileDefence_enabled", true]) exitWith {
        // A burst is many rounds; one report a second keeps the server's picture current.
        if (time < (_veh getVariable ["A3U_cmReportNext", 0])) exitWith {};
        _veh setVariable ["A3U_cmReportNext", time + 1];
        if (isServer) then { [_veh] call A3A_fnc_airCMDeployed } else { [_veh] remoteExecCall ["A3A_fnc_airCMDeployed", 2] };
    };

    // Legacy: one roll per burst.
    if ((_veh getVariable ["A3U_decoyCooldown", 0]) > time) exitWith {};
    _veh setVariable ["A3U_decoyCooldown", time + (missionNamespace getVariable ["A3U_decoyBurstCooldown", 2])];
    if (random 1 <= (missionNamespace getVariable ["A3U_airFlareDecoyChance", 0.5])) then {
        [_veh] spawn A3A_fnc_decoyIncomingMissile;
    };
}];
