#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_publishLockdown
    Publishes A3U_ASE_lockdownMarkers: every marker in a region at HEAT tier >= 3 (Lockdown).
    The ONLY ASE value sent to clients (DESIGN.md 3). Read by the fn_goUndercover ASE hook, which
    makes the checkpoint roll in those regions 20 points stricter. Broadcast only when it changes.
    Never set while ASE is off, so the client hook reads its default [] and upstream is unchanged.
*/

if (!ASE_READY) exitWith {};
private _list = [];
{
    if ((_y getOrDefault ["tier", 0]) >= 3) then { _list append (_y get "markers") };
} forEach (ASE_STATE get "regions");
// roadblocks generated after init are not in a region's marker list: add them by lookup
{
    if !(_x in _list) then {
        private _r = (ASE_STATE get "regions") getOrDefault [[_x] call A3U_ASE_fnc_regionOf, createHashMap];
        if ((_r getOrDefault ["tier", 0]) >= 3) then { _list pushBack _x };
    };
} forEach (missionNamespace getVariable ["controlsX", []]);
_list sort true;

if !(_list isEqualTo (missionNamespace getVariable ["A3U_ASE_lockdownMarkers", []])) then {
    missionNamespace setVariable ["A3U_ASE_lockdownMarkers", _list, true];
    ASE_LOG_1("ASE lockdown markers published: %1",count _list);
};
