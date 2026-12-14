#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Sends one man to a position on behalf of the tactical brain and records what he should do when
    he gets there. A3A_fnc_tacSettle (run every brain tick) finishes the order: it restores the AI
    features switched off for the move, sets the final stance and turns him toward the threat.

    A "fast" move is made upright with the AI's suppression response switched off, so a man told
    to cross open ground under fire actually crosses it instead of going to ground half way. He
    can still aim and shoot (TARGET / AUTOTARGET are never touched).

    Three things measured on a dedicated server that this relies on (do not "improve" them away):
      - the "COVER" feature must stay ON: a man with it disabled, in a group that knows of
        enemies, accepts the move order and then does not move a metre;
      - the group should have enableAttack false while men are moved individually: otherwise
        the leader's own attack orders replace the move order for some of them;
      - a man ALREADY on such an attack order (currentCommand "ATTACK") ignores doMove, doMove
        repeated, commandMove, doStop, doFollow, rejoining his group, a cleared target and a
        disabled "TARGET" feature; switching enableAttack off does not cancel orders already
        given. What releases him, every time it was tried, is the never-fire unit combat mode
        ("BLUE") set just before the move order. The hold-fire mode ("GREEN") only works about
        half the time. A3A_fnc_tacSettle gives him his own combat mode back on its next pass,
        once he is on the move order. Forgetting the target also cancels the attack, but it
        throws away what the group knows, so it is not used.

    Every unit this function touches is flagged A3A_tacTouched so A3A_fnc_tacRelease can put it
    back exactly as it was found and leave everybody else alone.

Arguments:
    0: <OBJECT> unit (local)
    1: <ARRAY>  destination AGL
    2: <STRING> stance on arrival: "UP", "MIDDLE", "DOWN" or "AUTO"
    3: <ARRAY>  position to watch on arrival, [] for none
    4: <BOOL>   fast move (see above)

Return Value:
    <NIL>

Scope: Server/HC (where the unit is local)
Environment: Any
Public: No

Example: [_unit, _pos, "MIDDLE", _threatPos, true] call A3A_fnc_tacMove;
*/

params ["_unit", "_pos", ["_settle", "AUTO"], ["_watch", []], ["_fast", true]];

if (!alive _unit || {!local _unit}) exitWith {};

_unit setVariable ["A3A_tacTouched", true];
_unit setVariable ["A3A_tacDest", [_pos, time, _settle, _watch]];

if (_fast) then {
    if !(_unit getVariable ["A3A_tacMoving", false]) then {
        _unit disableAI "SUPPRESSION";
        _unit setVariable ["A3A_tacMoving", true];
    };
    _unit setUnitPos "UP";
} else {
    _unit setUnitPos "MIDDLE";
};

// On the leader's attack order: break it off first (see the header). tacSettle hands his own combat
// mode back once he is on the move order, and repeats this if he is not.
if ((currentCommand _unit) isEqualTo "ATTACK") then {
    if (isNil {_unit getVariable "A3A_tacPrevMode"}) then {
        _unit setVariable ["A3A_tacPrevMode", unitCombatMode _unit];
    };
    _unit setUnitCombatMode "BLUE";
};

_unit forceSpeed -1;
_unit doWatch objNull;
_unit doMove _pos;

nil
