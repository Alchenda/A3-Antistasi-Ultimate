#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_coinSniperRoutine
    Runs one COIN counter-sniper pair (A3U_ASE_fnc_coinSniper). Server or headless client, scheduled.
    Spawns at the base marker, moves to the overwatch point, holds it with a "SENTRY" waypoint
    facing the incident, then returns to base after _duration seconds (upstream enemyReturnToBase).

    Params: side, base marker, overwatch position, incident position, unit classes, duration (s)
*/

params ["_side", "_base", "_overwatch", "_targPos", "_types", "_duration"];
private _spawnPos = [markerPos _base, 5, 60, 2, 0, -1, 0] call A3A_fnc_getSafePos;
private _grp = [_spawnPos, _side, _types] call A3A_fnc_spawnGroup;
if (isNull _grp || { units _grp isEqualTo [] }) exitWith { ServerInfo_1("ASE COIN sniper: spawn failed at %1",_base) };
{ [_x, nil, nil, "defence"] call A3A_fnc_NATOinit } forEach units _grp;

_grp setBehaviour "STEALTH";
_grp setCombatMode "RED";
private _wp = _grp addWaypoint [_overwatch, 0];
_wp setWaypointType "MOVE";
_wp setWaypointSpeed "NORMAL";
private _wp2 = _grp addWaypoint [_overwatch, 0];
_wp2 setWaypointType "SENTRY";
{ _x doWatch _targPos } forEach units _grp;

private _end = time + _duration;
waitUntil { sleep 20; time > _end || { ({ alive _x } count units _grp) == 0 } };
if ({ alive _x } count units _grp > 0) then { [_grp] spawn A3A_fnc_enemyReturnToBase };
