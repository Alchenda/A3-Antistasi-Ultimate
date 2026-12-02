#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_spawnExtras
    Spawns doctrine detachments at a location that is being spawned (A3U_ASE_fnc_onLocationSpawn).
    Environment: the machine that spawned the location, scheduled. Units get the upstream unit init
    (A3A_fnc_NATOinit, no marker, legacy pool as for other unpaid spawns) and an upstream
    "Patrol_Defend" patrol around the marker.

    Params: 0 _marker <STRING>  1 _side <SIDE>  2 _types <ARRAY> list of unit class arrays
*/

params ["_marker", "_side", "_types"];
private _centre = markerPos _marker;
private _groups = A3U_ASE_extraGroups getOrDefault [_marker, []];
A3U_ASE_extraGroups set [_marker, _groups];

{
    private _pos = [_centre, 10, 80, 2, 0, -1, 0] call A3A_fnc_getSafePos;
    private _grp = [_pos, _side, _x, false, true] call A3A_fnc_spawnGroup;
    if (isNull _grp) then { continue };
    {
        [_x] call A3A_fnc_NATOinit;
        _x setVariable ["A3U_ASE_extraMarker", _marker, true];
    } forEach units _grp;
    [_grp, "Patrol_Defend", 0, 100, -1, true, _centre, false] call A3A_fnc_patrolLoop;
    _groups pushBack _grp;
    sleep 0.5;
} forEach _types;

ServerInfo_3("ASE doctrine: %1 detachment group(s) added at %2 (%3)",count _groups,_marker,_side);

// The location may have despawned while we were spawning: then remove what we added at once.
if !(_marker in A3U_ASE_extraGroups) then {
    { { deleteVehicle _x } forEach units _x; deleteGroup _x } forEach (_groups select { !isNull _x });
};
