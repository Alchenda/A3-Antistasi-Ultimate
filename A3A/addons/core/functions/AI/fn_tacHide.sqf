#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic HIDE: something the squad cannot hurt has turned up (armour with no AT man in the
    group, a gunship overhead) or it is simply hopelessly outgunned. Riflemen stop shooting at it,
    which only gives them away, and get out of its sight: into buildings where a wall is between
    them and the threat, or behind anything that breaks the line, lying down.

    The men who CAN hurt it are turned loose instead of hidden:
      - AT men stalk the armour: they work round to a covered firing position off its side or
        rear inside launcher range and are free to fire;
      - AA men are free to engage aircraft.
    Smoke goes out between the squad and armour that is close.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (never; the brain leaves the tactic as soon as the threat is gone)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacHide;
*/

params ["_group", "_sit", "_state"];

private _now = time;

if !(_state getOrDefault ["init", false]) then {
    _state set ["init", true];
    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "GREEN";                       // hold fire, defend only
    _group setSpeedMode "FULL";
    _group enableAttack false;
};

if (_now < (_state getOrDefault ["next", 0])) exitWith {false};
_state set ["next", _now + 1.5 * (missionNamespace getVariable ["A3U_brain_reissueTime", 10])];

([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed"];

private _armor = _sit get "armor";
private _air = _sit get "air";

// The threat to hide FROM: the armour, else the aircraft, else the nearest enemy.
private _hideSit = _sit;
private _threatObj = if (!isNull _armor) then {_armor} else {_air};
if (!isNull _threatObj) then {
    private _entry = (_sit get "enemies") select {(_x select 3) isEqualTo _threatObj};
    if (_entry isNotEqualTo []) then {
        _hideSit = +_sit;
        _hideSit set ["threatPos", +((_entry select 0) select 4)];
    };
};
private _threat = _hideSit get "threatPos";

private _hunters = [];
private _hiders = [];
{
    (_x getVariable ["A3A_tacLauncher", [false, false]]) params ["_canAT", "_canAA"];    // set by A3A_fnc_tacAssess
    if ((_canAT && {!isNull _armor}) || {_canAA && {!isNull _air}}) then {
        _hunters pushBack _x;
    } else {
        _hiders pushBack _x;
    };
} forEach _fighters;

[_hiders, _hideSit, "DOWN", true, [], 45, "HIDE"] call A3A_fnc_tacTakeCover;

{
    private _unit = _x;
    _unit setUnitCombatMode "RED";
    _unit setVariable ["A3A_tacTouched", true];
    // no armour to hunt (or his launcher cannot hurt it): he is here for the aircraft
    if (isNull _armor || {!((_unit getVariable ["A3A_tacLauncher", [false, false]]) select 0)}) then {
        _unit doTarget _air;
        continue;
    };

    // AT man: get a side or rear shot from cover, inside launcher range
    private _d = _unit distance2D _threat;
    if (_d > 220 || {terrainIntersectASL [eyePos _unit, (AGLToASL _threat) vectorAdd [0, 0, 1.5]]}) then {
        // assume it is facing us: its sides and rear are worked out from where we believe it is,
        // not from its true heading
        private _hull = _threat getDir (_sit get "pos");
        private _bestPos = [];
        private _bestDist = 1e6;
        {
            private _p = _threat getPos [140, _hull + _x];
            private _cand = [_p select 0, _p select 1, 0];
            if (!surfaceIsWater _cand && {(_unit distance2D _cand) < _bestDist}) then {
                _bestDist = _unit distance2D _cand;
                _bestPos = _cand;
            };
        } forEach [110, -110, 160, -160];
        if (_bestPos isNotEqualTo []) then {
            private _cover = [_unit, _threat, 25, _bestPos, false] call A3A_fnc_tacFindCover;
            if (_cover isEqualTo []) then {_cover = _bestPos};
            [_unit, _cover, "MIDDLE", [_threat select 0, _threat select 1, 1.5], true] call A3A_fnc_tacMove;
        };
    } else {
        _unit doTarget _armor;
        _unit doFire _armor;
    };
} forEach _hunters;

// smoke between us and armour that is close enough to matter
if (!isNull _armor && {(_sit get "armorDist") < 200} && {_hiders isNotEqualTo []}) then {
    private _thrower = selectRandom _hiders;
    [_thrower, _thrower, _armor] spawn A3A_fnc_chargeWithSmoke;
};

false
