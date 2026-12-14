#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Sorts a group's men into the elements the tactical brain gives orders to.

    fighters: on foot, able to fight, free to move.
    fixed:    able to fight but not to be moved: mounted (vehicle crew, static gunners) or pinned
              in place by another system (tower sentries etc. have PATH switched off on purpose;
              dormant garrison units are woken by the brain first, so they do not land here).
    fire:     the base-of-fire part of the fighters (leader, MG, marksman, AT/AA, medic).
    move:     the maneuver part of the fighters (riflemen).

    Units another routine is steering right now ("maneuvering": building clear, legacy flank) and
    units that are fleeing, surrendering or treating a casualty are left out entirely.

Arguments:
    0: <GROUP>

Return Value:
    <ARRAY> [fighters, fixed, fire, move]

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: ([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed", "_fire", "_move"];
*/

params ["_group"];

private _leader = leader _group;
private _fighters = [];
private _fixed = [];
private _fire = [];
private _move = [];
private _haveTypes = !isNil "allMachineGuns";      // item categories exist once the campaign is set up

{
    if !([_x] call A3A_fnc_canFight) then {continue};
    if (!local _x) then {continue};
    if (!isNull objectParent _x) then {_fixed pushBack _x; continue};
    if (fleeing _x) then {continue};
    if (_x getVariable ["maneuvering", false]) then {continue};
    if (_x getVariable ["helping", false]) then {continue};
    if (!(_x checkAIFeature "PATH") && {!(_x getVariable ["A3A_dormant", false])}) then {_fixed pushBack _x; continue};

    _fighters pushBack _x;
    private _type = _x getVariable ["typeOfSoldier", ""];
    if (_type isEqualTo "" && {_haveTypes}) then {_type = _x call A3A_fnc_typeOfSoldier};
    if (_x isEqualTo _leader || {_type in ["MGMan", "Sniper", "ATMan", "AAMan", "Medic", "StaticGunner", "StaticMortar", "StaticBase"]}) then {
        _fire pushBack _x;
    } else {
        _move pushBack _x;
    };
} forEach (units _group);

[_fighters, _fixed, _fire, _move]
