#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic ASSAULT: close with the enemy.

    In the open the group advances by alternating bounds: one team runs forward to the next piece
    of cover (found with the same ray-tested finder the defence uses, searched around the point
    one bound closer to the enemy) while the other team covers it, then they swap. Inside the rush
    distance the bounding stops: smoke goes out once and everyone goes in together.

    Against an enemy in a building the existing drills are used instead: a grenade through the
    opening (A3A_fnc_tacticalGrenade keeps its own range, chance and cooldown gates) and the
    fireteam building clear (A3A_fnc_clearBuilding), with the rest of the group suppressing until
    the clearing team is close.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (the assault has gone in or been called off)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacAssault;
*/

params ["_group", "_sit", "_state"];

private _now = time;

if !(_state getOrDefault ["init", false]) then {
    _state set ["init", true];
    _state set ["start", _now];
    _state set ["turn", 0];
    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "RED";
    _group setSpeedMode "FULL";
    _group enableAttack false;                          // bounds are individual orders (see A3A_fnc_tacMove)
};

if ((_sit get "enemyCount") == 0) exitWith {true};

([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed", "_fire", "_move"];
if (_fighters isEqualTo []) exitWith {true};

private _threat = _sit get "threatPos";
private _watch = [_threat select 0, _threat select 1, 1.2];
private _dist = _sit get "dist";
private _nearest = _sit get "nearest";
private _rushDist = missionNamespace getVariable ["A3U_brain_rushDist", 40];

// A garrison does not chase beyond its leash.
if ((_sit get "threatHomeDist") > (_sit get "leash")) exitWith {
    _group setVariable ["A3A_tacNoAssaultUntil", _now + 60];
    true
};

// --- Final rush already ordered: let it play out -----------------------------------------------
if (_state getOrDefault ["rush", false]) exitWith {
    (_now - (_state get "rushStart")) > 30
};

// --- Enemy in a building ------------------------------------------------------------------------
if (_sit get "enemyInBuilding" && {_dist < 70} && {!isNull _nearest}) exitWith {
    if !(_state getOrDefault ["clearing", false]) then {
        _state set ["clearing", true];
        _state set ["clearStart", _now];
        private _building = nearestBuilding _nearest;

        if (missionNamespace getVariable ["A3U_tacticalAI_grenades", true]) then {
            private _gMin = missionNamespace getVariable ["A3U_grenade_minRange", 12];
            private _gMax = missionNamespace getVariable ["A3U_grenade_maxRange", 35];
            private _idx = _fighters findIf {((_x distance _nearest) >= _gMin) && {(_x distance _nearest) <= _gMax}};
            if (_idx != -1) then {[_fighters select _idx, getPosATL _nearest] call A3A_fnc_tacticalGrenade};
        };

        if (!isNull _building && {!(_building getVariable ["assaulted", false])} && {_move isNotEqualTo []}) then {
            if (missionNamespace getVariable ["A3U_tacticalAI_buildingClear", true]) then {
                [+_move, _nearest, _building] spawn A3A_fnc_clearBuilding;
            } else {
                {[_x, _threat, "AUTO", [], true] call A3A_fnc_tacMove} forEach _move;
            };
        };
    };
    // the suppression helper lifts fire by itself once our men are near the target
    [(_fire + _fixed) select {isNil {_x getVariable "A3A_tacDest"}}, _sit] call A3A_fnc_tacSuppressFire;
    (_now - (_state get "clearStart")) > 60
};

// --- Final rush --------------------------------------------------------------------------------
if (_dist <= _rushDist + 10) exitWith {
    _state set ["rush", true];
    _state set ["rushStart", _now];
    _group enableAttack true;                           // from here the leader may send men at targets himself
    if (!isNull _nearest) then {
        private _idx = _fighters findIf {_x isNotEqualTo (leader _group)};
        if (_idx != -1) then {[_fighters select _idx, _fighters select _idx, _nearest] spawn A3A_fnc_chargeWithSmoke};
    };
    {
        [_x, _threat, "AUTO", [], true] call A3A_fnc_tacMove;
    } forEach _fighters;
    false
};

// --- Alternating bounds -------------------------------------------------------------------------
if (_now < (_state getOrDefault ["next", 0])) exitWith {false};
_state set ["next", _now + (missionNamespace getVariable ["A3U_brain_boundInterval", 8])];

private _turn = _state get "turn";
_state set ["turn", 1 - _turn];

private _bounding = [];
private _covering = [];
{
    if ((_forEachIndex % 2) == _turn) then {_bounding pushBack _x} else {_covering pushBack _x};
} forEach _fighters;

private _bound = missionNamespace getVariable ["A3U_brain_boundDist", 30];
_group setVariable ["A3A_tacCoverTaken", []];
{
    private _d = _x distance2D _threat;
    if (_d <= _rushDist) then {continue};
    private _step = _bound min (_d - _rushDist);
    private _ahead = (getPosATL _x) getPos [_step, _x getDir _threat];
    private _aheadPos = [_ahead select 0, _ahead select 1, 0];
    private _pos = [_x, _threat, 15, _aheadPos, false] call A3A_fnc_tacFindCover;
    // no cover up there: still make the bound, and go prone at the end of it
    if (_pos isEqualTo []) then {
        [_x, _aheadPos, "DOWN", _watch, true] call A3A_fnc_tacMove;
    } else {
        [_x, _pos, "MIDDLE", _watch, true] call A3A_fnc_tacMove;
    };
    _x setVariable ["A3A_tacHeld", []];
} forEach _bounding;

[(_covering + _fixed) select {isNil {_x getVariable "A3A_tacDest"}}, _sit] call A3A_fnc_tacSuppressFire;

// called off if it has dragged on without getting anywhere
(_now - (_state get "start")) > (missionNamespace getVariable ["A3U_brain_assaultTimeout", 150])
