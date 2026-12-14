#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic SUPPRESS: win the firefight from where the group is. The base of fire (machine guns,
    marksmen, mounted and static gunners, and the riflemen on a slower rhythm) keeps the believed
    enemy positions under fire while everyone not yet behind something gets into cover.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (never; the brain reconsiders after the commitment time)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacSuppress;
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
_state set ["next", time + (missionNamespace getVariable ["A3U_brain_reissueTime", 10])];

([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed", "_fire", "_move"];

[_fighters, _sit, "MIDDLE", (_sit get "buildingsNear") > 0] call A3A_fnc_tacTakeCover;

// men still running for cover do not stop to shoot
private _shooters = (_fire + _move + _fixed) select {isNil {_x getVariable "A3A_tacDest"}};
[_shooters, _sit] call A3A_fnc_tacSuppressFire;

false
