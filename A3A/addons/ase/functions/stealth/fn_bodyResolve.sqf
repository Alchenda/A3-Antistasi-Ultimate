#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_bodyResolve
    Ends the tracking of one quiet-kill body (the caller has already removed the entry).

    Found (finder given), DESIGN.md 5.2:
      - BODY_FOUND incident at the body (dispatched: police in towns, the ladder elsewhere)
      - the deferred upstream reaction: aggression [side, 0.5, 45 min] and city support [-1, 1]
      - the finder's group reacts as upstream would have to the kill: A3A_fnc_AIreactOnKill on the
        finder's owner (recent damage, support call against the killer, local artillery)
    Never found (finder objNull: body deleted, timed out or evicted): counted, nothing else.

    Params: 0 _entry <ARRAY> [body, side, pos, killTime, killer, [aggro, minutes, citySupport]]
            1 _finder <OBJECT> objNull = never found
*/

params ["_entry", "_finder"];
_entry params ["_body", "_side", "_pos", "_t", "_killer", "_deferred"];
private _state = ASE_STATE;

if (isNull _finder) exitWith {
    _state set ["bodiesLost", (_state getOrDefault ["bodiesLost", 0]) + 1];
    ASE_LOG_2("ASE stealth: body at %1 never found (%2 s after the kill)",_pos,round (serverTime - _t));
};

_state set ["bodiesFound", (_state getOrDefault ["bodiesFound", 0]) + 1];
private _bodyPos = [_pos, getPosATL _body] select (!isNull _body);
Info_3("ASE stealth: body found at %1 by %2 after %3 s",_bodyPos,typeOf _finder,round (serverTime - _t));

["BODY_FOUND", _bodyPos, _side, 1, "bodyScan"] call A3U_ASE_fnc_reportIncident;

// Same calls, and the same scheduled remoteExec, as upstream fn_enemyUnitKilledEH (addAggression
// waits on a lock, so it cannot run in this unscheduled scan). These and the finder reaction are
// skipped before the campaign has started, when those systems do not exist yet (self-test only).
_deferred params [["_aggro", 0.5], ["_minutes", 45], ["_city", true]];
if (isNil "prestigeIsChanging") exitWith {};
[_side, _aggro, _minutes] remoteExec ["A3A_fnc_addAggression", 2];
if (_city) then { [-1, 1, _bodyPos] remoteExec ["A3A_fnc_citySupportChange", 2] };

if (!isNull _body && { !isNull _killer } && { alive _killer }) then {
    // AIreactOnKill runs where the group is local, scheduled (remoteExec spawns it there)
    [_body, group _finder, _killer] remoteExec ["A3A_fnc_AIreactOnKill", _finder];
};
