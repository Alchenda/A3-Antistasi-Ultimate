#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Finishes the individual move orders given by A3A_fnc_tacMove. Called once per brain tick.
    A man counts as arrived when he is at his destination, when the engine reports the move
    complete, or when the order is older than the timeout (so nobody keeps running forever with
    his suppression response switched off because a destination turned out to be unreachable).
    Until then it keeps the order alive: orders the leader's own commands replaced or wiped are
    given again, and a man on the leader's attack order is broken off it first (A3A_fnc_tacMove).

Arguments:
    0: <GROUP>

Return Value:
    <NUMBER> men still on the move

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group] call A3A_fnc_tacSettle;
*/

params ["_group"];

private _timeout = missionNamespace getVariable ["A3U_brain_moveTimeout", 45];
private _moving = 0;

{
    private _order = _x getVariable ["A3A_tacDest", []];
    if (_order isEqualTo []) then {continue};
    if (!alive _x) then {_x setVariable ["A3A_tacDest", nil]; continue};

    _order params ["_pos", "_stamp", "_stance", "_watch", ["_retries", 0]];
    private _age = time - _stamp;
    private _dist = _x distance _pos;
    private _idle = _age > 4 && {unitReady _x};

    // "Ready" well short of the destination means the order was wiped, not completed (the leader
    // calls his men back into formation now and then). Give it again, twice at most.
    if (_idle && {_dist > 8} && {_retries < 2} && {_age <= _timeout}) then {
        _x setVariable ["A3A_tacDest", [_pos, _stamp, _stance, _watch, _retries + 1]];
        _x doMove _pos;
        _moving = _moving + 1;
        continue;
    };

    if (_dist < 2.5 || {_age > _timeout} || {_idle}) then {
        if (_x getVariable ["A3A_tacMoving", false]) then {
            _x enableAI "SUPPRESSION";
            _x setVariable ["A3A_tacMoving", false];
        };
        private _prevMode = _x getVariable "A3A_tacPrevMode";
        if (!isNil "_prevMode") then {
            _x setUnitCombatMode _prevMode;                 // was put on never-fire to break off an attack order
            _x setVariable ["A3A_tacPrevMode", nil];
        };
        _x setUnitPos _stance;
        _x setVariable ["A3A_tacStance", _stance];
        if (_watch isNotEqualTo []) then {_x doWatch _watch};
        _x setVariable ["A3A_tacDest", nil];
    } else {
        _moving = _moving + 1;
        private _command = currentCommand _x;
        if (_command isEqualTo "MOVE") then {
            // on his way: a man taken off an attack order (A3A_fnc_tacMove) may shoot again
            private _prevMode = _x getVariable "A3A_tacPrevMode";
            if (!isNil "_prevMode") then {
                _x setUnitCombatMode _prevMode;
                _x setVariable ["A3A_tacPrevMode", nil];
            };
        } else {
            // The leader's own orders can replace ours. An attack order has to be broken off before
            // a move order is accepted (see A3A_fnc_tacMove); anything else is simply given again.
            if (_age > 2) then {
                if (_command isEqualTo "ATTACK") then {
                    if (isNil {_x getVariable "A3A_tacPrevMode"}) then {
                        _x setVariable ["A3A_tacPrevMode", unitCombatMode _x];
                    };
                    _x setUnitCombatMode "BLUE";
                };
                _x doMove _pos;
            };
        };
    };
} forEach (units _group);

_moving
