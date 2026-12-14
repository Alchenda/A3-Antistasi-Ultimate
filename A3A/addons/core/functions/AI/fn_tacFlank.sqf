#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic FLANK: fix and flank. The base of fire keeps the enemy's head down while the riflemen
    swing round one side and hit him from there.

    Which side is a decision, not a coin toss: both routes are scored for concealment (trees,
    rocks, walls, buildings along the way), for ground that hides the swing from the enemy's
    believed position, for water, and for the group's leash. The better one is taken; if neither
    is usable the tactic gives up and the group is barred from flanking again for a while.

    Stages:  1 swing out to the side   2 close to the form-up point on his flank
             3 fire is lifted and the maneuver element goes in

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (the flank attack has gone in, or could not be made)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacFlank;
*/

params ["_group", "_sit", "_state"];

([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed", "_fire", "_move"];
private _threat = _sit get "threatPos";
private _watch = [_threat select 0, _threat select 1, 1.2];
private _now = time;
private _stage = _state getOrDefault ["stage", 0];

private _fnc_giveUp = {
    _group setVariable ["A3A_tacNoFlankUntil", _now + (missionNamespace getVariable ["A3U_brain_flankRetry", 90])];
    true
};

// --- Plan --------------------------------------------------------------------------------------
if (_stage == 0) exitWith {
    if (count _move < (missionNamespace getVariable ["A3U_brain_flankMinUnits", 2])) exitWith {call _fnc_giveUp};

    private _lpos = _sit get "pos";
    private _dist = _sit get "dist";
    private _axis = _lpos getDir _threat;
    private _angle = missionNamespace getVariable ["A3U_brain_flankAngle", 70];
    if (((leader _group) getVariable ["unitPrefix", ""]) in ["SF", "elite"]) then {_angle = _angle + 20};    // wider, deeper hook
    private _standoff = (missionNamespace getVariable ["A3U_brain_flankStandoff", 45]) max ((_dist * 0.3) min 80);
    private _threatEye = AGLToASL [_threat select 0, _threat select 1, 1.5];
    private _home = _sit get "home";
    private _leash = _sit get "leash";
    private _coverTypes = ["TREE", "SMALL TREE", "BUSH", "ROCK", "ROCKS", "WALL", "HOUSE"];

    private _bestScore = -1e6;
    private _bestMid = [];
    private _bestFlank = [];
    {
        private _m = _lpos getPos [(_dist * 0.6) max 40, _axis + _x * 55];
        private _mid = [_m select 0, _m select 1, 0];
        private _f = _threat getPos [_standoff, _axis + 180 + _x * _angle];
        private _flank = [_f select 0, _f select 1, 0];

        private _score = random 0.2;
        if (surfaceIsWater _mid || {surfaceIsWater _flank}) then {_score = _score - 100};
        if ((_flank distance2D _home) > _leash) then {_score = _score - 100};
        _score = _score + 0.05 * ((count (nearestTerrainObjects [_mid, _coverTypes, 25, false, true])) min 10);
        _score = _score + 0.05 * ((count (nearestTerrainObjects [_flank, _coverTypes, 25, false, true])) min 10);
        if (terrainIntersectASL [_threatEye, (AGLToASL _mid) vectorAdd [0, 0, 1.5]]) then {_score = _score + 0.5};
        if (terrainIntersectASL [_threatEye, (AGLToASL _flank) vectorAdd [0, 0, 1.5]]) then {_score = _score + 0.2};

        if (_score > _bestScore) then {_bestScore = _score; _bestMid = _mid; _bestFlank = _flank};
    } forEach [-1, 1];

    if (_bestScore < -50) exitWith {call _fnc_giveUp};

    _state set ["stage", 1];
    _state set ["stageStart", _now];
    _state set ["mid", _bestMid];
    _state set ["flank", _bestFlank];
    _state set ["men", +_move];

    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "YELLOW";
    _group setSpeedMode "FULL";
    _group enableAttack false;

    {
        private _p = _bestMid getPos [2 + random 5, random 360];
        [_x, [_p select 0, _p select 1, 0], "MIDDLE", _watch, true] call A3A_fnc_tacMove;
    } forEach _move;
    [_fire, _sit, "MIDDLE", (_sit get "buildingsNear") > 0] call A3A_fnc_tacTakeCover;
    [_fire + _fixed, _sit, true] call A3A_fnc_tacSuppressFire;

    false
};

// --- Execute -----------------------------------------------------------------------------------
private _men = (_state get "men") select {[_x] call A3A_fnc_canFight};
_state set ["men", _men];
if (_men isEqualTo []) exitWith {call _fnc_giveUp};

private _elapsed = _now - (_state get "stageStart");
private _fnc_arrived = {
    params ["_pos", "_radius"];
    ({(_x distance2D _pos) < _radius} count _men) >= ((count _men) / 2)
};

private _done = false;
switch (_stage) do {
    case 1: {
        [(_fire + _fixed) select {isNil {_x getVariable "A3A_tacDest"}}, _sit] call A3A_fnc_tacSuppressFire;
        if ([_state get "mid", 20] call _fnc_arrived || {_elapsed > 45}) then {
            _state set ["stage", 2];
            _state set ["stageStart", _now];
            private _flank = _state get "flank";
            {
                private _p = _flank getPos [2 + random 5, random 360];
                [_x, [_p select 0, _p select 1, 0], "MIDDLE", _watch, true] call A3A_fnc_tacMove;
            } forEach _men;
        };
    };
    case 2: {
        [(_fire + _fixed) select {isNil {_x getVariable "A3A_tacDest"}}, _sit] call A3A_fnc_tacSuppressFire;
        if ([_state get "flank", 20] call _fnc_arrived || {_elapsed > 50}) then {
            _state set ["stage", 3];
            _state set ["stageStart", _now];
            // lift fire: the base of fire only watches from here on (tacSuppressFire would refuse
            // anyway once our own men are near the target)
            {_x doWatch _watch} forEach (_fire + _fixed);
            {
                _x setUnitCombatMode "RED";
                [_x, _threat, "AUTO", [], false] call A3A_fnc_tacMove;
                _x setUnitPos "AUTO";
            } forEach _men;
        };
    };
    case 3: {
        if ((_sit get "enemyCount") == 0 || {_elapsed > 45}) then {_done = true};
    };
};

_done
