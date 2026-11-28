#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    Single source of truth for group "confidence" (morale under fire), 0.0 .. 1.0.

    0.0 = routed / fully suppressed, 1.0 = full confidence (default).

    Confidence is decayed elsewhere (A3A_fnc_reactSuppression) and recovered
    LAZILY here: every reader advances the stored value by the time elapsed since
    the last update, so no separate recovery loop is needed. Cheap and
    side-effect-safe to call frequently.

    Arguments:
        0: _group <GROUP>

    Return Value:
        _confidence <NUMBER> 0.0 .. 1.0
*/

params ["_group"];
if (isNull _group) exitWith {1};

private _c = _group getVariable ["A3A_groupConfidence", 1.0];
private _t = _group getVariable ["A3A_confStamp", time];

// Lazy time-based recovery toward full confidence
private _rate = missionNamespace getVariable ["A3U_supp_confRecoverRate", 0.03];

// Rally: a living leader near his men steadies them, so they recover faster; if the leader is dead/null
// the group rallies at the base rate (optionally slightly slower). Cheap, side-effect-safe, same return
// contract. Tunables live in fn_initVarUltimate.sqf (A3U_rally_*, toggle A3U_tacticalAI_rally).
if (missionNamespace getVariable ["A3U_tacticalAI_rally", true]) then {
    private _leader = leader _group;
    if (!isNull _leader && {alive _leader}) then {
        // Is the leader actually with (near) his men? Measure to the group as a whole cheaply.
        private _rallyRadius = missionNamespace getVariable ["A3U_rally_radius", 50];
        private _near = (units _group) findIf {_x isNotEqualTo _leader && {alive _x} && {_x distance _leader <= _rallyRadius}};
        if (_near != -1) then {
            _rate = _rate * (missionNamespace getVariable ["A3U_rally_recoverMul", 1.5]);
        };
    } else {
        // Leaderless group rallies no faster than base (optionally slower).
        _rate = _rate * (missionNamespace getVariable ["A3U_rally_noLeaderMul", 1.0]);
    };
};

_c = (_c + (time - _t) * _rate) min 1.0;

_group setVariable ["A3A_groupConfidence", _c];
_group setVariable ["A3A_confStamp", time];

_c
