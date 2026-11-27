#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    Organized fighting withdrawal (TACTICAL_AI Stage 4 / AI_AUDIT T5).

    Instead of routing off-map or surrendering, a badly-broken group falls back
    toward the nearest friendly location (or, failing that, straight away from the
    enemy) while KEEPING its weapons and cohesion, then resumes normal AI once it
    reaches the fallback. Original work; nothing ported.

    Gated by A3U_tacticalAI_withdraw. Triggered from fn_attackDrillAI's Hide branch
    when group confidence is very low. Must run where the group is local.

    Arguments:
        0: _groupX <GROUP>

    Return Value:
        none
*/

params ["_groupX"];
if (isNull _groupX) exitWith {};
if (!local _groupX) exitWith {};
if !(missionNamespace getVariable ["A3U_tacticalAI_withdraw", true]) exitWith {};
if (_groupX getVariable ["A3A_withdrawing", false]) exitWith {};

private _leader = leader _groupX;
if (isNull _leader) exitWith {};
private _side = side _groupX;
private _enemy = _groupX call A3A_fnc_nearEnemy;
private _fallback = missionNamespace getVariable ["A3U_withdraw_fallbackDist", 250];

// Prefer falling back toward the nearest friendly (unspawned-or-owned) location; else straight
// away from the known enemy. Same friendly-location set fn_fleeToSide uses.
private _dest = [];
private _potentials = (outposts + airportsX + resourcesX + factories + seaports + milbases) select {
    (sidesX getVariable [_x, sideUnknown]) == _side
};
if (_potentials isNotEqualTo []) then {
    _dest = getMarkerPos ([_potentials, _leader] call BIS_fnc_nearestPosition);
} else {
    private _awayDir = if (!isNull _enemy) then {_enemy getDir _leader} else {random 360};
    _dest = _leader getPos [_fallback, _awayDir];
};

// Bound back a limited distance rather than sprinting across the whole map.
if (_leader distance _dest > _fallback * 1.2) then {
    _dest = _leader getPos [_fallback, _leader getDir _dest];
};

_groupX setVariable ["A3A_withdrawing", true];
_groupX setBehaviour "COMBAT";   // keep weapons up and return fire while falling back
_groupX setCombatMode "YELLOW";
_groupX setSpeedMode "FULL";
{
    _x setVariable ["maneuvering", false];
    _x forceSpeed -1;
    _x doMove _dest;
} forEach ((units _groupX) select {alive _x && {isNull objectParent _x}});

// Resume normal AI once the group reaches the fallback (or times out / is wiped).
[_groupX, _dest] spawn {
    params ["_groupX", "_dest"];
    private _timeOut = time + (missionNamespace getVariable ["A3U_withdraw_timeout", 90]);
    waitUntil {
        sleep 5;
        isNull _groupX
            || {time > _timeOut}
            || {((units _groupX) select {alive _x}) isEqualTo []}
            || {(leader _groupX) distance _dest < 30}
    };
    if (!isNull _groupX) then {
        _groupX setSpeedMode "LIMITED";
        _groupX call A3A_fnc_recallGroup;
        _groupX setVariable ["A3A_withdrawing", false];
    };
};
