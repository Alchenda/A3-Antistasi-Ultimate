#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic SEARCH: contact has been lost but the fight is too recent to shrug off.

    A garrison stands to: it goes back to (or stays in) its positions facing where the enemy was
    last believed to be. A patrol sweeps: the riflemen move up on the last known position at a
    crouch while the base of fire watches over them, then the base of fire closes up. Nobody is
    told where the enemy actually is; the sweep goes to where he was last SEEN.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (never; the brain ends the contact after A3U_brain_contactTimeout)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacSearch;
*/

params ["_group", "_sit", "_state"];

private _now = time;
private _garrison = (_sit get "role") isEqualTo "GARRISON";
private _lastKnown = _sit get "lastKnown";

// Nothing to sweep toward, or not ours to go looking: hold and watch.
if (_garrison || {_lastKnown isEqualTo []} || {(_lastKnown distance2D (_sit get "home")) > (_sit get "leash")}) exitWith {
    [_group, _sit, _state] call A3A_fnc_tacHold
};

if !(_state getOrDefault ["init", false]) then {
    _state set ["init", true];
    _state set ["start", _now];
    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "YELLOW";
    _group setSpeedMode "NORMAL";
    _group enableAttack true;
};

if (_now < (_state getOrDefault ["next", 0])) exitWith {false};
_state set ["next", _now + 2 * (missionNamespace getVariable ["A3U_brain_reissueTime", 10])];

([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed", "_fire", "_move"];
private _watch = [_lastKnown select 0, _lastKnown select 1, 1.2];
private _radius = missionNamespace getVariable ["A3U_search_radius", 40];

// riflemen sweep through the area, everyone else follows up 30 m short of it
{
    private _p = _lastKnown getPos [random _radius, random 360];
    [_x, [_p select 0, _p select 1, 0], "MIDDLE", [], false] call A3A_fnc_tacMove;
    _x setVariable ["A3A_tacHeld", []];
} forEach _move;

if ((_now - (_state get "start")) > 15) then {
    private _short = _lastKnown getPos [30, _lastKnown getDir (_sit get "pos")];
    {
        private _p = _short getPos [random 8, random 360];
        [_x, [_p select 0, _p select 1, 0], "MIDDLE", _watch, false] call A3A_fnc_tacMove;
        _x setVariable ["A3A_tacHeld", []];
    } forEach _fire;
} else {
    {_x doWatch _watch} forEach (_fire + _fixed);
};

false
