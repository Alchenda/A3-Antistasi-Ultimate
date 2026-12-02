#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_policeRoutine
    Spawns and runs one ladder rung 1 police response. Modelled on upstream SUP_QRFRoutine.
    Environment: server or headless client (started by A3A_fnc_scheduler via remoteExec), scheduled.

    The vehicle and crew are created by upstream A3A_fnc_createAttackVehicle (pool "defence",
    so their deaths do not charge the legacy pool twice), which also gives them the upstream
    QRF drive / dismount / search behaviour at the target. The response ends when the time is
    up or the police are beaten, and they return to base like any QRF.
    Phase 5 adds the forensic sweep and escalation on top of this routine.

    Params: name, side, base marker, target pos, vehicle class, troop type, cost, duration (s)
*/

params ["_name", "_side", "_base", "_targPos", "_vehType", "_troopType", "_cost", "_duration"];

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
private _endTime = time + _duration;
waitUntil {
    sleep 20;
    time > _endTime || { ({ _x call A3A_fnc_canFight } count _units) <= (count _units) * 0.25 }
};
ServerInfo_1("ASE police %1: done - returning to base",_name);

[_veh] spawn A3A_fnc_VEHDespawner;
{ if (!isNull _x) then { [_x] spawn A3A_fnc_enemyReturnToBase } } forEach [_crewGroup, _cargoGroup];
