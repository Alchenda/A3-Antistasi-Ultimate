#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic HOLD: fight from cover on the ground the group stands on. Everybody takes covered
    firing positions (garrisons prefer building positions and are pulled back onto their own
    ground first if they have drifted off it), fires at will and stays put: the leader is stopped
    from sending individual men off to "engage", which is what normally drags a defending squad
    out of its positions one man at a time.

    Also the reaction to fire from an enemy the group cannot place: cover from the bearing the
    fire came from.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (never; the brain reconsiders after the commitment time)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacHold;
*/

params ["_group", "_sit", "_state"];

if !(_state getOrDefault ["init", false]) then {
    _state set ["init", true];
    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "YELLOW";
    _group setSpeedMode "NORMAL";
    _group enableAttack false;
};

if (time < (_state getOrDefault ["next", 0])) exitWith {false};
_state set ["next", time + 2 * (missionNamespace getVariable ["A3U_brain_reissueTime", 10])];

([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed"];

private _garrison = (_sit get "role") isEqualTo "GARRISON";
private _center = [];
private _radius = -1;
if (_garrison && {(_sit get "homeDist") > 60}) then {
    _center = _sit get "home";
    _radius = 60;
};

[_fighters, _sit, "MIDDLE", _garrison || {(_sit get "buildingsNear") > 0}, _center, _radius] call A3A_fnc_tacTakeCover;

private _threat = _sit get "threatPos";
private _watch = [_threat select 0, _threat select 1, 1.2];
{_x doWatch _watch} forEach _fixed;

false
