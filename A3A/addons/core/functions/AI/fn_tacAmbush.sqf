#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic AMBUSH: the group has seen the enemy and nothing suggests the enemy has engaged it yet.
    Instead of plinking away at long range it gets into cover, holds its fire and lets him come.
    The ambush is sprung, with everything at once, when:
      - he is inside the spring distance and in view,
      - the group comes under fire or takes a hit (it has been seen),
      - he is walking away again, or
      - the patience of the leader runs out (a disciplined leader waits longer and lets him closer).

    Once sprung the group is "compromised" for the rest of the contact and will not try again.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (the ambush has been sprung)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacAmbush;
*/

params ["_group", "_sit", "_state"];

private _now = time;
([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed"];

if !(_state getOrDefault ["init", false]) then {
    _state set ["init", true];
    private _disc = ([_group] call A3A_fnc_tacTraits) get "discipline";
    // discipline 0 -> springs early and far out, discipline 1 -> waits, lets them in close
    _state set ["spring", (missionNamespace getVariable ["A3U_brain_ambushRange", 110]) * (1.3 - 0.6 * _disc)];
    _state set ["deadline", _now + (missionNamespace getVariable ["A3U_brain_ambushMaxWait", 90]) * (0.5 + _disc)];
    _state set ["startDist", _sit get "dist"];

    _group setCombatMode "GREEN";                       // hold fire, defend only
    if (_sit get "night") then {_group setBehaviourStrong "STEALTH"};
    _group setSpeedMode "NORMAL";
    _group enableAttack false;

    [_fighters, _sit, "DOWN", (_sit get "role") isEqualTo "GARRISON" || {(_sit get "buildingsNear") > 0}] call A3A_fnc_tacTakeCover;
    private _threat = _sit get "threatPos";
    private _watch = [_threat select 0, _threat select 1, 1.2];
    {_x doWatch _watch} forEach _fixed;
};

private _dist = _sit get "dist";
private _spring = _sit get "underFire"
    || {_dist <= (_state get "spring") && {_sit get "visible"}}
    || {_now > (_state get "deadline")}
    || {_dist > (_state get "startDist") + 80}
    || {(_sit get "enemyCount") == 0};

if (!_spring) exitWith {false};

_group setVariable ["A3A_tacCompromised", true];
_group setBehaviourStrong "COMBAT";
_group setCombatMode "RED";
_group enableAttack true;

private _nearest = _sit get "nearest";
if (!isNull _nearest) then {
    {
        _x doTarget _nearest;
        _x doFire _nearest;
    } forEach (_fighters + _fixed);
};
[_fighters + _fixed, _sit, true] call A3A_fnc_tacSuppressFire;

true
