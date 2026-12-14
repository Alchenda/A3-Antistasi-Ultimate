#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Individual reaction to danger that A3A_fnc_reactSuppression (rounds passing close) does not
    cover: a blast nearby, or being hit. The man gets down for a few seconds, his group's
    confidence takes a small knock, and the group's tactical brain is woken so the leader reacts
    now rather than on the next slow PATCOM tick.

    The stance is handed back afterwards: to "UP" if the brain has him on the move, otherwise to
    whatever stance the brain last settled him in.

Arguments:
    0: <OBJECT> the unit
    1: <STRING> "explosion" or "hit"
    2: <OBJECT> who did it, if known

Return Value:
    <NIL>

Scope: Server/HC (where the unit is local); called from unit event handlers in fn_NATOinit
Environment: Any
Public: No

Example: [_unit, "hit", _source] call A3A_fnc_tacDangerReact;
*/

params ["_unit", ["_cause", "hit"], ["_source", objNull]];

if (!alive _unit || {!local _unit} || {isPlayer _unit}) exitWith {};
if !(missionNamespace getVariable ["A3U_tacticalAI_danger", true]) exitWith {};
if (time < (_unit getVariable ["A3A_tacDangerCd", 0])) exitWith {};
_unit setVariable ["A3A_tacDangerCd", time + (missionNamespace getVariable ["A3U_danger_throttle", 3])];

private _group = group _unit;
if (isNull _group) exitWith {};
if (!isNull _source && {(side group _source) isEqualTo (side _group)}) exitWith {};     // own side: an accident, not an attack

_group setVariable ["A3A_tacLastHit", time];

// morale
if (missionNamespace getVariable ["A3U_tacticalAI_suppression", true]) then {
    private _knock = if (_cause isEqualTo "explosion") then {
        missionNamespace getVariable ["A3U_danger_explosionConfHit", 0.05]
    } else {
        missionNamespace getVariable ["A3U_danger_hitConfHit", 0.05]
    };
    private _conf = [_group] call A3A_fnc_groupConfidence;
    [_group, _conf - _knock, time] call A3A_fnc_setGroupConfidence;
};

// the leader reacts now
[_group, _cause, _source] call A3A_fnc_tacWake;

// the man gets down (on foot, and not in the middle of a drill another routine is running)
if (isNull objectParent _unit && {!(_unit getVariable ["maneuvering", false])}) then {
    if (_cause isEqualTo "explosion" || {random 1 < 0.6}) then {
        private _proneTime = (missionNamespace getVariable ["A3U_danger_proneTime", 6]) + random 3;
        _unit setVariable ["A3A_tacTouched", true];
        _unit setVariable ["A3A_tacProneUntil", time + _proneTime];     // the contact drill leaves him down
        _unit setUnitPos "DOWN";
        [_unit, _proneTime] spawn {
            params ["_unit", "_proneTime"];
            sleep _proneTime;
            if (!alive _unit) exitWith {};
            if (isNil {_unit getVariable "A3A_tacDest"}) then {
                _unit setUnitPos (_unit getVariable ["A3A_tacStance", "AUTO"]);
            } else {
                _unit setUnitPos "UP";
            };
        };
    };
};

nil
