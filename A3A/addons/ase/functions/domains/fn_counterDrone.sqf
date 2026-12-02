#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_counterDrone
    Asymmetric doctrine L2 (DESIGN.md 5.6), every 60 s tick: each living rebel UAV inside a region
    at Asym level 2+ is revealed to the enemy groups within 2 km, so their AA and riflemen can
    engage it. The design's extra spawned AA vehicle is not implemented: reveal-only is the
    design's own first fallback (D-54).
*/

if (!ASE_FLAG("A3U_ASE_domains")) exitWith {};
private _uavs = allUnitsUAV select { alive _x && { side _x == teamPlayer } };
if (_uavs isEqualTo []) exitWith {};

private _regions = ASE_STATE get "regions";
{
    private _uav = _x;
    private _region = _regions getOrDefault [[getPosATL _uav] call A3U_ASE_fnc_regionOf, createHashMap];
    if (((_region getOrDefault ["doctrine", [0, 0, 0, 0, 0]]) select ASE_DOM_ASYM) < 2) then { continue };
    private _groups = allGroups select { (side _x == Occupants || { side _x == Invaders }) && { alive leader _x } && { (leader _x) distance2D _uav < 2000 } };
    { [_x, [_uav, 4]] remoteExec ["reveal", leader _x] } forEach _groups;
    ASE_LOG_2("ASE doctrine Asym L2: rebel UAV %1 revealed to %2 groups",typeOf _uav,count _groups);
} forEach _uavs;
