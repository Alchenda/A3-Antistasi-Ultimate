/*
Author: Antistasi Ultimate
    Server-side record of "this friendly aircraft has just released countermeasures". Reported by the
    machine that flies the aircraft (Fired handler in A3A_fnc_airDefenceInit), at most once a second.

    - Stamps the release time; A3A_fnc_airMissileTrack reads it to decide whether countermeasures are
      in the air while the pilot holds the right geometry.
    - Once per burst, picks up any missile already homing on the aircraft that the launch warning did
      not report, so every inbound missile ends up tracked.
    - Once per burst, when no player is flying, rolls the legacy A3U_airFlareDecoyChance: AI pilots cannot
      fly the geometry, so a successful roll defeats the missiles within A3U_decoyScanRadius for
      A3U_decoyTrackTime seconds, as the old decoy did.

Arguments:
    0: <OBJECT> The aircraft

Return Value:
    <NIL>

Scope: Server
Environment: Any
Public: No

Example:
    [_veh] remoteExecCall ["A3A_fnc_airCMDeployed", 2];
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params [["_veh", objNull, [objNull]]];

if (!isServer) exitWith {};
if (!alive _veh) exitWith {};

_veh setVariable ["A3U_cmTime", time];

if (time < (_veh getVariable ["A3U_cmBurstNext", 0])) exitWith {};
_veh setVariable ["A3U_cmBurstNext", time + (missionNamespace getVariable ["A3U_decoyBurstCooldown", 2])];

private _tracked = _veh getVariable ["A3U_trackedMissiles", []];
{
    if (!(_x in _tracked) && { (missileTarget _x) isEqualTo _veh }) then {
        [_veh, _x, typeOf _x, (getShotParents _x) param [0, objNull]] call A3A_fnc_airMissileIncoming;
    };
} forEach (nearestObjects [_veh, ["MissileBase"], missionNamespace getVariable ["A3U_decoyScanRadius", 1500]]);

if (!isPlayer (currentPilot _veh) && { random 1 <= (missionNamespace getVariable ["A3U_airFlareDecoyChance", 0.5]) }) then {
    _veh setVariable ["A3U_cmAutoDefeat", time + (missionNamespace getVariable ["A3U_decoyTrackTime", 6])];
};
