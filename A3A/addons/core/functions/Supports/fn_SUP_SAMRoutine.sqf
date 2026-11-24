/*  Maintains SAM launcher support

Environment: Server, must be spawned

Arguments:
    <ARRAY> Active support data, see initSupports
    <OBJECT> SAM launcher vehicle
    <GROUP> Crew group for vehicle
    <SCALAR> Delay time in seconds
    <SCALAR> Amount of information to reveal to rebels, 0-1
*/

#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_suppData", "_launcher", "_group", "_delay", "_reveal"];
_suppData params ["_supportName", "_side", "_suppType", "_center", "_radius", "_suppTarget"];

sleep _delay;

_launcher addEventHandler ["Fired", {
    params ["_launcher", "_weapon", "_muzzle", "_mode", "_ammo", "_magazine", "_projectile", "_gunner"];
    _launcher setVariable ["A3A_currentMissile", _projectile];
}];

private _targetObj = objNull;
private _timeout = time + 900;
private _targTimeout = 0;
private _acquisition = 0;
private _missiles = 4;
while {true} do
{
    // check if launcher/crew are intact
    if !(canFire _launcher and gunner _launcher call A3A_fnc_canFight) exitWith {
        Info_1("%1 has been destroyed or disabled, aborting routine",_supportName);
    };

    // check if we're past the active time/missiles
    if (time > _timeout or _missiles <= 0) exitWith {
        Info_1("%1 has timed out or run out of missiles, aborting",_supportName);
    };

    if (isNull _targetObj) then
    {
        if (_suppTarget isEqualTo []) then { sleep 5; continue };
            
        // New target sent
        _targetObj = _suppTarget select 0;
        if !(alive _targetObj) exitWith {
            _suppTarget resize 0;
            Debug_1("%1 skips target, as it is already dead",_supportName);
            continue;
        };
        Debug_2("Next target for %2 is %1",_suppTarget,_supportName);

        [_reveal, getPosATL _targetObj, _side, "SAM", _targetObj, 60] spawn A3A_fnc_showInterceptedSupportCall;
        
        _targTimeout = (time + 120);
        _acquisition = 0;
    };

    //Target no longer valid
    if (!canMove _targetObj or time > _targTimeout) then {
        Debug_1("%1 target lost or destroyed, returning to idle",_supportName);
        _suppTarget resize 0;
        _targetObj = objNull;
        _launcher doWatch objNull;
        continue;
    };

    // Update acquisition depending on line of sight and target altitude.
    private _dir = _launcher getDir _targetObj;
    private _intercept = (getPosASL _launcher) getPos [250, _dir] vectorAdd [0,0,300];
    private _isBlocked = terrainIntersectASL [_intercept, getPosASL _targetObj];
    _launcher doWatch _intercept;
    // Acquisition tunables live in fn_initVarUltimate.sqf (A3U_sam*).
    if (_isBlocked) then {
        // Terrain masks the target: shed lock quickly so ducking behind a ridge actually breaks the
        // engagement instead of only delaying it. Rewards nap-of-earth routing past known SAM sites.
        _acquisition = (_acquisition - (missionNamespace getVariable ["A3U_samBlockedLockLoss", 0.3])) max 0;
    } else {
        // Clear LOS: acquisition speed scales with the target's height above ground. A nap-of-earth
        // aircraft (at/below A3U_samAltMin) effectively can't be locked; it climbs linearly to the full
        // rate at A3U_samAltMax. This rewards flying low/tactically and keeps low helicopters survivable
        // while leaving high-altitude cruising exposed as before. See docs/ARCHITECTURE.md (system 2).
        private _agl = (getPosATL _targetObj) select 2;
        private _gain = linearConversion [(missionNamespace getVariable ["A3U_samAltMin", 30]), (missionNamespace getVariable ["A3U_samAltMax", 150]), _agl, 0, (missionNamespace getVariable ["A3U_samAcqGainMax", 0.1]), true];
        _acquisition = (_acquisition + _gain) min 1;
    };
    if (_acquisition < 1) then { sleep 1; continue };

    // wait for previous missile to have effect (or not)
    if (alive (_launcher getVariable ["A3A_currentMissile", objNull])) then { sleep 1; continue };

    // Actually fire
     Debug("Firing at target");
    _launcher reveal [_targetObj, 4];           // does this do anything?
    _targetObj confirmSensorTarget [_side, true];
    // Only share this aircraft contact with the rest of the side briefly. Previously 300s, which let
    // every AA asset on the map hold a lock on the player for 5 minutes off a single detection; a
    // short window lets the contact decay so distant AA can't track you without their own line of
    // sight. Tunable A3U_samContactShareTime (fn_initVarUltimate.sqf). See docs/ARCHITECTURE.md (system 2).
    _side reportRemoteTarget [_targetObj, (missionNamespace getVariable ["A3U_samContactShareTime", 30])];
    _launcher fireAtTarget [_targetObj];
    [_reveal, getPosATL _targetObj, _side, "SAM", _targetObj, 60] spawn A3A_fnc_showInterceptedSupportCall;
    _missiles = _missiles - 1;
    _targTimeout = (time + 120);
    sleep 1;
};

_suppData set [4, 0];       // zero radius to signal termination

[_launcher] spawn A3A_fnc_vehDespawner;
[_group] spawn A3A_fnc_groupDespawner;
