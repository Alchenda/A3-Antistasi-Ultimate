#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_policeRoutine
    Spawns and runs one ladder rung 1 police response. Modelled on upstream SUP_QRFRoutine.
    Environment: server or headless client (started by A3A_fnc_scheduler via remoteExec), scheduled.

    The vehicle and crew are created by upstream A3A_fnc_createAttackVehicle (pool "defence",
    so their deaths do not charge the legacy pool twice), which also gives them the upstream
    QRF drive / dismount / search behaviour at the target.

    Forensic sweep (Phase 5, DESIGN.md 5.7): once a police unit is within 200 m of the target, both
    groups get a cycle of SAD waypoints within 150 m of it for _sweepTime seconds. Every 20 s the
    owner (this machine) checks whether police know about a rebel within 200 m (knowsAbout > 1.5)
    or lost a unit, and reports to A3U_ASE_fnc_policeEvaluate on the server, which adds the
    evidence check and escalates. The response ends when the sweep is over, the time is up, or the
    police are beaten, and they return to base like any QRF.

    Params: name, side, base marker, target pos, vehicle class, troop type, cost, duration (s),
            sweep time (s, optional, default 360)
*/

params ["_name", "_side", "_base", "_targPos", "_vehType", "_troopType", "_cost", "_duration", ["_sweepTime", 360]];

private _data = [_vehType, _troopType, "defence", [], _side, _base, _targPos] call A3A_fnc_createAttackVehicle;
if !(_data isEqualType []) exitWith {
    Info_2("ASE police %1: could not spawn at %2 - refunded",_name,_base);
    [_cost, _side, "defence"] remoteExecCall ["A3A_fnc_addEnemyResources", 2];
};
_data params ["_veh", "_crewGroup", "_cargoGroup"];
ServerInfo_3("ASE police %1: %2 from %3",_name,typeOf _veh,_base);

// Free the spawn place once the car has left (same as createAttackForceLand).
[_veh] spawn {
    params ["_veh"];
    sleep 60;
    if (isNull _veh) exitWith {};
    private _place = _veh getVariable "spawnPlace";
    if (!isNil "_place") then { [_place] call A3A_fnc_freeSpawnPositions; _veh setVariable ["spawnPlace", nil] };
};

private _units = units _crewGroup + units _cargoGroup;
private _initial = count _units;
private _endTime = time + _duration;
private _sweepEnd = -1;
private _sweepDone = false;

private _fnc_sweepWaypoints = {
    params ["_grp"];
    if (isNull _grp || { units _grp isEqualTo [] }) exitWith {};
    for "_i" from count waypoints _grp - 1 to 0 step -1 do { deleteWaypoint [_grp, _i] };
    for "_i" from 1 to 3 do {
        private _wp = _grp addWaypoint [_targPos getPos [30 + random 120, random 360], 0];
        _wp setWaypointType "SAD";
        _wp setWaypointBehaviour "AWARE";
        _wp setWaypointSpeed "LIMITED";
    };
    (_grp addWaypoint [_targPos, 0]) setWaypointType "CYCLE";
};

waitUntil {
    sleep 20;
    private _able = { _x call A3A_fnc_canFight } count _units;
    if (_sweepEnd < 0 && { (_units findIf { alive _x && { _x distance2D _targPos < 200 } }) != -1 }) then {
        _sweepEnd = time + _sweepTime;
        { [_x] call _fnc_sweepWaypoints } forEach [_crewGroup, _cargoGroup];
        ServerInfo_2("ASE police %1: sweeping for %2 s",_name,round _sweepTime);
    };
    private _lost = _able < _initial;
    if (!_sweepDone && { _sweepEnd > 0 || _lost }) then {
        private _found = (units teamPlayer inAreaArray [_targPos, 200, 200]) findIf {
            private _rebel = _x;
            (_units findIf { alive _x && { _x knowsAbout _rebel > 1.5 } }) != -1
        } != -1;
        private _final = _sweepEnd > 0 && { time > _sweepEnd };
        [_name, _side, _targPos, _found, _lost, _final] remoteExecCall ["A3U_ASE_fnc_policeEvaluate", 2];
        if (_found || _lost || _final) then { _sweepDone = true };
    };
    time > _endTime || { _sweepDone && { _sweepEnd > 0 } && { time > _sweepEnd } } || { _able <= _initial * 0.25 }
};
ServerInfo_1("ASE police %1: done - returning to base",_name);

[_veh] spawn A3A_fnc_VEHDespawner;
{ if (!isNull _x) then { [_x] spawn A3A_fnc_enemyReturnToBase } } forEach [_crewGroup, _cargoGroup];
