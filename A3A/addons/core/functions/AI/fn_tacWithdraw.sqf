#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic WITHDRAW: break contact in good order instead of standing to be shot or bolting.

    Where to: a garrison goes back to its own ground. Anyone else picks the best of three lines
    of retreat away from the enemy, preferring ground that hides the destination from the enemy's
    believed position, then concealment, then the direction of home.

    How: smoke first, then by bounds. The riflemen run while the base of fire covers them; once
    they are on their way the base of fire follows and the men already back cover it in turn.
    When most of the group is back the tactic ends, the group steadies (a confidence bonus) and
    it will not withdraw again for a while: it turns round and holds.

    (A3A_fnc_fightingWithdrawal is the older single-move version used by attackDrillAI groups.)

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (the group is back, or the move timed out)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacWithdraw;
*/

params ["_group", "_sit", "_state"];

private _now = time;
([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed", "_fire", "_move"];
if (_fighters isEqualTo []) exitWith {true};

private _threat = _sit get "threatPos";
private _watch = [_threat select 0, _threat select 1, 1.2];
private _stage = _state getOrDefault ["stage", 0];

// --- Plan and first bound ------------------------------------------------------------------------
if (_stage == 0) exitWith {
    private _lpos = _sit get "pos";
    private _home = _sit get "home";
    private _dest = [];

    if ((_sit get "role") isEqualTo "GARRISON") then {
        _dest = +_home;
    } else {
        private _fallback = missionNamespace getVariable ["A3U_brain_withdrawDist", 220];
        private _away = _threat getDir _lpos;
        private _threatEye = AGLToASL [_threat select 0, _threat select 1, 1.5];
        private _homeDist = _lpos distance2D _home;
        private _bestScore = -1e6;
        {
            private _p = _lpos getPos [_fallback, _away + _x];
            private _cand = [_p select 0, _p select 1, 0];
            private _score = random 0.2;
            if (surfaceIsWater _cand) then {_score = _score - 100};
            if (terrainIntersectASL [_threatEye, (AGLToASL _cand) vectorAdd [0, 0, 1.5]]) then {_score = _score + 1};
            _score = _score + 0.05 * ((count (nearestTerrainObjects [_cand, ["TREE", "ROCK", "ROCKS", "WALL", "HOUSE"], 30, false, true])) min 10);
            if ((_cand distance2D _home) < _homeDist) then {_score = _score + 0.3};
            if (_score > _bestScore) then {_bestScore = _score; _dest = _cand};
        } forEach [0, -45, 45];
    };

    _state set ["stage", 1];
    _state set ["stageStart", _now];
    _state set ["start", _now];
    _state set ["dest", _dest];

    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "YELLOW";
    _group setSpeedMode "FULL";
    _group enableAttack false;

    // smoke between us and them (chargeWithSmoke keeps its own magazine and cooldown checks)
    private _nearest = _sit get "nearest";
    if (!isNull _nearest) then {
        private _throwers = +_fire;
        if (count _throwers > 2) then {_throwers resize 2};
        {[_x, _x, _nearest] spawn A3A_fnc_chargeWithSmoke} forEach _throwers;
    };

    private _first = if (_move isEqualTo []) then {_fighters} else {_move};
    {
        private _p = _dest getPos [3 + random 8, random 360];
        [_x, [_p select 0, _p select 1, 0], "MIDDLE", _watch, true] call A3A_fnc_tacMove;
        _x setVariable ["A3A_tacHeld", []];
    } forEach _first;
    [(_fire + _fixed) select {isNil {_x getVariable "A3A_tacDest"}}, _sit, true] call A3A_fnc_tacSuppressFire;

    false
};

private _dest = _state get "dest";
private _elapsed = _now - (_state get "stageStart");

// --- Second bound: the base of fire follows -------------------------------------------------------
if (_stage == 1) exitWith {
    if (_elapsed > (missionNamespace getVariable ["A3U_brain_withdrawCoverTime", 10])) then {
        _state set ["stage", 2];
        _state set ["stageStart", _now];
        {
            if ((_x distance2D _dest) > 30 && {isNil {_x getVariable "A3A_tacDest"}}) then {
                private _p = _dest getPos [3 + random 8, random 360];
                [_x, [_p select 0, _p select 1, 0], "MIDDLE", _watch, true] call A3A_fnc_tacMove;
                _x setVariable ["A3A_tacHeld", []];
            };
        } forEach _fighters;
        // whoever is already back covers the rest
        [_fighters select {(_x distance2D _dest) <= 30}, _sit, true] call A3A_fnc_tacSuppressFire;
    };
    false
};

// --- Arrival ---------------------------------------------------------------------------------------
private _back = {(_x distance2D _dest) < 35} count _fighters;
if (_back >= 0.6 * (count _fighters) || {(_now - (_state get "start")) > (missionNamespace getVariable ["A3U_withdraw_timeout", 90])}) exitWith {
    _group setVariable ["A3A_tacNoWithdrawUntil", _now + (missionNamespace getVariable ["A3U_brain_withdrawRetry", 120])];
    // out of the fire and back together: the group steadies
    private _conf = [_group] call A3A_fnc_groupConfidence;
    [_group, _conf + (missionNamespace getVariable ["A3U_brain_withdrawRally", 0.25]), _now] call A3A_fnc_setGroupConfidence;
    true
};

false
