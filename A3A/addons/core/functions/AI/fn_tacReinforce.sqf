#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic REINFORCE: a patrol that received a contact report over the radio net
    (A3A_fnc_tacRadioReceive) and chose to respond moves toward the reported position. It moves
    as a formed group, alert, and stops short: from the stand-off distance on it no longer
    "reinforces" but sweeps forward (SEARCH) and fights whatever it actually finds with the normal
    tactics. The reported position is what the sender believed, passed on with radio error.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess (threatPos is the reported position)
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (arrived at the stand-off distance)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacReinforce;
*/

params ["_group", "_sit", "_state"];

private _now = time;
private _dest = _sit get "reinforcePos";
if (_dest isEqualTo []) then {_dest = _sit get "threatPos"};
private _leader = leader _group;

// Arrived: the nearest enemy we know of is inside the stand-off distance, or we are standing on
// the reported spot (the report was off, or they have moved on).
if ((_sit get "dist") < (missionNamespace getVariable ["A3U_radio_reinforceStandoff", 150]) || {(_leader distance2D _dest) < 50}) exitWith {
    // close enough: forget the report, sweep the reported position from here
    _group setVariable ["A3A_tacReinforce", nil];
    _group setVariable ["A3A_tacLastKnown", [_dest, _now]];
    true
};

if !(_state getOrDefault ["init", false]) then {
    _state set ["init", true];
    _group setBehaviourStrong "AWARE";
    _group setCombatMode "YELLOW";
    _group setSpeedMode "FULL";
    _group setFormation "WEDGE";
    _group enableAttack true;
};

if (_now < (_state getOrDefault ["next", 0])) exitWith {false};
_state set ["next", _now + 20];

private _veh = objectParent _leader;
if (isNull _veh) then {
    _leader setVariable ["A3A_tacTouched", true];
    _leader doMove _dest;
    {
        if (_x isNotEqualTo _leader && {alive _x} && {isNull objectParent _x}) then {_x doFollow _leader};
    } forEach (units _group);
} else {
    _veh doMove _dest;
};

false
