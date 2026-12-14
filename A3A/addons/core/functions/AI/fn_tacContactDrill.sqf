#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Immediate action on contact: what every man does in the first seconds, before the leader has
    worked out what is going on. Men in the open drop to a knee or go prone and face the threat;
    a patrol shakes out of column into line. Deliberately does NOT change the combat mode: a group
    that has spotted the enemy first keeps its option to hold fire (see A3A_fnc_tacAmbush).

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess

Return Value:
    <NIL>

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit] call A3A_fnc_tacContactDrill;
*/

params ["_group", "_sit"];

if (_sit get "vehicleMode") exitWith {};

([_group] call A3A_fnc_tacUnits) params ["_fighters"];
private _leader = leader _group;
private _threat = _sit get "threatPos";
private _watch = [_threat select 0, _threat select 1, 1.2];
// when rounds are already coming in, more of them hit the dirt
private _proneChance = [0.35, 0.75] select (_sit get "underFire" || {_sit get "unknown"});

{
    if ([getPosASL _x] call A3A_fnc_isBuildingPosition) then {continue};        // already behind walls
    private _stance = if (_x isNotEqualTo _leader && {random 1 < _proneChance}) then {"DOWN"} else {"MIDDLE"};
    // a man a blast or a hit has just put on the ground (A3A_fnc_tacDangerReact) stays there
    if (time < (_x getVariable ["A3A_tacProneUntil", 0])) then {_stance = "DOWN"};
    _x setVariable ["A3A_tacTouched", true];
    _x setVariable ["A3A_tacStance", _stance];
    _x setUnitPos _stance;
    _x doWatch _watch;
} forEach _fighters;

if ((_sit get "role") isNotEqualTo "GARRISON") then {
    _group setFormation "LINE";
};

nil
