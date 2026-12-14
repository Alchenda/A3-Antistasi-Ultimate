#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
#pragma hemtt ignore_variables ["_thisScript"]
/*
Maintainer: Antistasi Ultimate
    The tactical brain: one short-lived script per group IN CONTACT. Started by A3A_fnc_tacWake,
    it takes the group over from PATCOM for the length of the fight and hands it back afterwards.
    See docs/TACTICAL_BRAIN.md.

    Each tick it runs the cycle a section leader runs:

        contact   immediate action drill (A3A_fnc_tacContactDrill), a moment to take it in
        assess    what do we know: who, where, how many, what have we got (A3A_fnc_tacAssess)
        decide    one tactic, held for a commitment time (A3A_fnc_tacSelect)
        act       the tactic's own routine issues the orders (A3A_fnc_tac<Tactic>)
        report    tell the neighbours over the radio net (A3A_fnc_tacRadioReport)

    While it runs, A3A_fnc_patrolCommander leaves the group alone (group var A3A_tacBrainActive).
    It ends when the group has had no known enemy for A3U_brain_contactTimeout, is wiped out,
    changes owner, gains a player, or is claimed by another controller (A3A_fnc_attackDrillAI).
    Costs nothing while a group is not in contact: there is no brain then.

Arguments:
    0: <GROUP>
    1: <STRING> what woke it: "contact", "fire", "hit", "explosion", "kill" or "reinforce"
    2: <OBJECT|ARRAY> the shooter if known, or the reported position for "reinforce"

Return Value:
    <NIL>

Scope: Server/HC (where the group is local)
Environment: Scheduled (spawned by A3A_fnc_tacWake only)
Public: No

Example: [_group, "contact"] spawn A3A_fnc_tacBrain;
*/

params ["_group", ["_cause", "contact"], ["_source", objNull]];

if (isNull _group || {!local _group}) exitWith {
    if (!isNull _group) then {_group setVariable ["A3A_tacBrainActive", false]};
};

_group setVariable ["A3A_tacBrainActive", true];
_group setVariable ["A3A_tacBrainHandle", _thisScript];
_group setVariable ["A3A_tacContactStart", time];

private _debug = missionNamespace getVariable ["A3U_brain_debug", false];
private _traits = [_group] call A3A_fnc_tacTraits;

// Dormant garrison men (fn_distance P8) have pathfinding switched off; they need it back to fight.
{
    if (local _x && {_x getVariable ["A3A_dormant", false]}) then {
        _x enableAI "PATH";
        _x setVariable ["A3A_dormant", false];
    };
} forEach (units _group);

// PATCOM's patrol waypoint would keep walking the leader - and everybody in formation behind him -
// along his round while the brain is trying to fight. Complete it where he stands. PATCOM lays a
// fresh one on its first tick after the hand-back, as it does whenever none is active.
private _wp = currentWaypoint _group;
if (_wp < count (waypoints _group)) then {
    [_group, _wp] setWaypointType "MOVE";
    [_group, _wp] setWaypointPosition [getPosASL (leader _group), -1];
};

// From here the brain places the men. The leader's own "attack that man" orders are switched off at
// once: a man who has been given one ignores move orders until it is cancelled (A3A_fnc_tacMove).
// Tactics that want the leader's initiative back (final rush, search, a sprung ambush) re-enable it.
_group enableAttack false;

// --- Contact ----------------------------------------------------------------------------------
private _sit = [_group] call A3A_fnc_tacAssess;
if (_cause isNotEqualTo "reinforce") then {
    [_group, _sit] call A3A_fnc_tacContactDrill;
    sleep (2 + random 3);                               // the leader takes it in
};

private _tick = missionNamespace getVariable ["A3U_brain_tick", 5];
private _tactic = "";
private _since = time;
private _state = createHashMap;
private _done = false;
private _lastContact = time;
private _hadContact = false;
private _nextStatics = time + 20;

while {true} do {
    if (isNull _group) exitWith {};
    if (!local _group) exitWith {};
    private _alive = (units _group) select {alive _x};
    if (_alive isEqualTo []) exitWith {};
    if ((_alive findIf {isPlayer _x}) != -1) exitWith {};
    if !(isNil {_group getVariable "A3A_AIScriptHandle"}) exitWith {};
    if !(missionNamespace getVariable ["A3U_tacticalAI_brain", true]) exitWith {};

    [_group] call A3A_fnc_tacSettle;
    _sit = [_group] call A3A_fnc_tacAssess;

    // --- Is there still a fight? ---------------------------------------------------------------
    if ((_sit get "enemyCount") > 0) then {
        _lastContact = time;
        _hadContact = true;
    };
    private _quiet = time - _lastContact;
    private _limit = call {
        if (_sit get "reinforcing") exitWith {1e6};                                 // bounded by the report's own expiry
        if (_hadContact) exitWith {missionNamespace getVariable ["A3U_brain_contactTimeout", 75]};
        missionNamespace getVariable ["A3U_brain_unknownTimeout", 40]
    };
    if (_quiet > _limit) exitWith {};
    if ((_sit get "enemyCount") == 0 && {!_hadContact} && {!(_sit get "reinforcing")} && {!(_sit get "unknown")}) exitWith {
        // Nothing the brain counts as a threat (e.g. PATCOM still tracks a downed or captive man).
        // Stand aside for a while so PATCOM's own attack order handles it instead of re-waking us.
        _group setVariable ["A3A_tacWakeCd", time + 30];
    };

    // --- Decide -------------------------------------------------------------------------------
    private _new = [_group, _sit, _tactic, time - _since, _done] call A3A_fnc_tacSelect;
    if (_new isNotEqualTo _tactic || {_done}) then {
        if (_debug) then {
            Info_3("tacBrain %1: %2 -> %3", _group, _tactic, _new);
            if (missionNamespace getVariable ["PATCOM_DEBUG", false]) then {
                [leader _group, _new, 10, "Yellow"] call A3A_fnc_debugText3D;
            };
        };
        _tactic = _new;
        _since = time;
        _state = createHashMap;
        _done = false;
        _group setVariable ["A3A_tacTactic", _tactic, _debug];
    };

    // --- Act ----------------------------------------------------------------------------------
    _done = switch (_tactic) do {
        case "HOLD":      { [_group, _sit, _state] call A3A_fnc_tacHold };
        case "SUPPRESS":  { [_group, _sit, _state] call A3A_fnc_tacSuppress };
        case "FLANK":     { [_group, _sit, _state] call A3A_fnc_tacFlank };
        case "ASSAULT":   { [_group, _sit, _state] call A3A_fnc_tacAssault };
        case "AMBUSH":    { [_group, _sit, _state] call A3A_fnc_tacAmbush };
        case "HIDE":      { [_group, _sit, _state] call A3A_fnc_tacHide };
        case "WITHDRAW":  { [_group, _sit, _state] call A3A_fnc_tacWithdraw };
        case "SEARCH":    { [_group, _sit, _state] call A3A_fnc_tacSearch };
        case "REINFORCE": { [_group, _sit, _state] call A3A_fnc_tacReinforce };
        case "VEHICLE":   { [_group, _sit, _state] call A3A_fnc_tacVehicle };
        default           { false };
    };
    if (isNil "_done") then {_done = false};

    // --- Side jobs -----------------------------------------------------------------------------
    [_group, _sit] call A3A_fnc_tacRadioReport;

    // Empty static weapons nearby get manned (this is what PATCOM does for a group in combat).
    if (time > _nextStatics && {!(_sit get "vehicleMode")} && {_tactic in ["HOLD", "SUPPRESS", "AMBUSH"]} && {missionNamespace getVariable ["PATCOM_AI_STATICS", false]}) then {
        _nextStatics = time + 60;
        [_group] call A3A_fnc_patrolArmStatics;
    };

    sleep (_tick + random 1);
};

if (_debug) then {
    Info_2("tacBrain %1: released (last tactic %2)", _group, _tactic);
};
[_group, false] call A3A_fnc_tacRelease;

nil
