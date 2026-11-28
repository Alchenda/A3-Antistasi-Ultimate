#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Concentrate a group's fire on the single highest-value known enemy. Scores
    candidates (players, MG/AT weapon holders, leaders, proximity) and points the
    whole group at the winner. Sticky: once a focus is chosen it is held for
    A3U_focusFire_holdTime so the group doesn't thrash, and it is cleared when the
    focus dies or goes unknown. Cheap: one pass per tick.

Arguments:
    <GROUP> _group the firing group (must be local)
    <ARRAY> _objectives the group's enemyList result; each entry index 4 is the
            enemy OBJECT (same shape as nearTargets entries)

Return Value:
    <OBJECT> the focused enemy, or objNull if none chosen

Scope: Server/HC (must run where _group is LOCAL)
Environment: Any (call)

Example: [_group, _objectives] call A3A_fnc_focusFire;
*/

params ["_group", "_objectives"];

if (!(missionNamespace getVariable ["A3U_tacticalAI_focusFire", true])) exitWith {objNull};
if (isNil "_group" || {isNull _group}) exitWith {objNull};
if (!local _group) exitWith {objNull};                  // act where the group is local

private _leader = leader _group;
if (isNull _leader) exitWith {objNull};

// --- Honour an existing, still-valid focus (don't thrash) -------------------
private _holdTime = missionNamespace getVariable ["A3U_focusFire_holdTime", 8];
private _curFocus = _group getVariable ["A3A_focusTarget", objNull];
private _curStamp = _group getVariable ["A3A_focusStamp", -1e11];

// If the current focus is dead or no longer known, drop it immediately.
if (!isNull _curFocus) then {
    private _stillKnown = (_leader targetKnowledge _curFocus) select 0;
    if (!alive _curFocus || {!_stillKnown}) then {
        _group setVariable ["A3A_focusTarget", objNull];
        _group setVariable ["A3A_focusStamp", -1e11];
        _curFocus = objNull;
    };
};

// Within the hold window and focus still valid -> leave it alone.
if (!isNull _curFocus && {time - _curStamp < _holdTime}) exitWith {_curFocus};

if (isNil "_objectives" || {_objectives isEqualTo []}) exitWith {_curFocus};

// --- Build the candidate list (alive + known) -------------------------------
private _candidates = [];
{
    private _eny = _x select 4;
    if (!isNull _eny && {alive _eny} && {[_eny] call A3A_fnc_canFight}) then {
        private _known = (_leader targetKnowledge _eny) select 0;
        if (_known) then {_candidates pushBack _eny};
    };
} forEach _objectives;
if (_candidates isEqualTo []) exitWith {_curFocus};

// --- Score each candidate ---------------------------------------------------
private _best = objNull;
private _bestScore = -1e9;
private _leaderPos = position _leader;
{
    private _eny = _x;
    private _score = 0;

    // Players are the biggest threat / highest value.
    if (isPlayer _eny) then {_score = _score + 100};

    // MG / AT crew-served or support weapons are priority kills.
    private _pw = [primaryWeapon _eny] call BIS_fnc_baseWeapon;
    if (_pw in allMachineGuns) then {_score = _score + 40};
    if (secondaryWeapon _eny != "") then {_score = _score + 35};   // launcher (AT/AA)

    // Leaders degrade the enemy's command if removed.
    if (_eny == leader (group _eny)) then {_score = _score + 15};

    // Nearer targets are easier to concentrate on; closer => higher score.
    private _d = _eny distance _leaderPos;
    _score = _score + (200 - (_d min 200)) * 0.1;      // up to +20 for point-blank

    if (_score > _bestScore) then {
        _bestScore = _score;
        _best = _eny;
    };
} forEach _candidates;

if (isNull _best) exitWith {_curFocus};

// If the winner is the same object we're already on, just refresh the stamp
// (keeps the hold window alive without re-issuing doTarget churn).
if (_best == _curFocus) exitWith {
    _group setVariable ["A3A_focusStamp", time];
    _curFocus
};

// --- Commit the new focus ---------------------------------------------------
_group setVariable ["A3A_focusTarget", _best];
_group setVariable ["A3A_focusStamp", time];
{_x doTarget _best} forEach (units _group);
_group reveal [_best, 1.5];

_best
