#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    Suppression / confidence reaction. Called from the FiredNear EH (installed in
    NATOinit by another agent) as a THROTTLED reaction to rounds passing close to
    a unit. Original work, inspired by DCO-style suppression (nothing ported).

    Must run where _unit is LOCAL (knowledge/skill ops are locality sensitive).

    Steps:
        A) Decay the group's confidence (scaled by how close the round passed;
           SF/elite resist).
        B) Temporarily degrade this unit's aiming skills, auto-restoring after a
           delay if not re-suppressed.
        C) Chance to break to cover (only on foot, rate-limited).
        D) When confidence is low and the unit is exposed, chance to pop
           concealment smoke toward the threat.

    Arguments:
        0: _unit     <OBJECT> the unit that was shot at
        1: _firer    <OBJECT> who fired (may be objNull / unknown)
        2: _distance <NUMBER> how close the round passed, metres

    Return Value:
        none
*/

params ["_unit", ["_firer", objNull], ["_distance", 999]];

// Locality / liveness guards (cheap, bail early)
if (!isServer && {!local _unit}) exitWith {};
if (!alive _unit) exitWith {};
if (isNull _unit) exitWith {};

// Master gate
if !(missionNamespace getVariable ["A3U_tacticalAI_suppression", true]) exitWith {};

// Players react for themselves
if (isPlayer _unit) exitWith {};

private _grp = group _unit;
if (isNull _grp) exitWith {};

// ---------------------------------------------------------------------------
// STEP A — confidence decay
// ---------------------------------------------------------------------------
private _conf = [_grp] call A3A_fnc_groupConfidence;  // recovers first

private _decay = (missionNamespace getVariable ["A3U_supp_confDecayPerHit", 0.08]);
// Scale with closeness: full decay for point-blank (<5 m), tapering to ~0 by ~30 m
private _closeMul = switch (true) do {
    case (_distance < 5):  { 1 };
    case (_distance > 30): { 0 };
    default { 1 - ((_distance - 5) / 25) };   // linear 1 -> 0 across 5..30 m
};
_decay = _decay * _closeMul;

// SF / elite hold their nerve
if (((leader _grp) getVariable ["unitPrefix", ""]) in ["SF", "elite"]) then {
    _decay = _decay * (missionNamespace getVariable ["A3U_supp_sfResist", 0.5]);
};

_conf = (_conf - _decay) max 0;
// Write via the central setter so an HC-owned group's decayed confidence is mirrored to
// the server for the morale contagion loop to read (see A3A_fnc_setGroupConfidence).
[_grp, _conf, time] call A3A_fnc_setGroupConfidence;

// Flag the unit as currently suppressed (read by unitGetToCover forced path + restore)
_unit setVariable ["A3A_suppressed", true];
_unit setVariable ["A3A_suppStamp", time];

// Nothing more to do if effectively nothing came close
if (_closeMul <= 0) exitWith {};

// ---------------------------------------------------------------------------
// STEP B — accuracy degrade (restored lazily by a scheduled spawn)
// ---------------------------------------------------------------------------
private _penalty = (missionNamespace getVariable ["A3U_supp_accuracyPenalty", 0.4]) max 0 min 1;
if (_penalty > 0) then {
    // Save pristine originals exactly once, so we never drift upward over time
    if (isNil {_unit getVariable "A3A_suppSkillOrig"}) then {
        _unit setVariable ["A3A_suppSkillOrig", [
            _unit skill "aimingAccuracy",
            _unit skill "aimingShake",
            _unit skill "aimingSpeed"
        ]];
    };
    (_unit getVariable ["A3A_suppSkillOrig", [1,1,1]]) params ["_oAcc", "_oShake", "_oSpeed"];
    // Only ever LOWER (never exceed original -> implicitly respects aiAccuracyCeiling)
    _unit setSkill ["aimingAccuracy", _oAcc * (1 - _penalty)];
    _unit setSkill ["aimingShake",    _oShake * (1 - _penalty)];
    _unit setSkill ["aimingSpeed",    _oSpeed * (1 - _penalty)];

    private _restoreAfter = (missionNamespace getVariable ["A3U_supp_accuracyRestore", 6]) max 1;
    [_unit, _restoreAfter] spawn {
        params ["_unit", "_restoreAfter"];
        private _stamp = _unit getVariable ["A3A_suppStamp", time];
        sleep _restoreAfter;
        if (isNull _unit) exitWith {};
        // Only restore if not re-suppressed since we started waiting
        if ((_unit getVariable ["A3A_suppStamp", 0]) isNotEqualTo _stamp) exitWith {};
        _unit setVariable ["A3A_suppressed", false];
        if (!alive _unit) exitWith {};
        (_unit getVariable ["A3A_suppSkillOrig", []]) params [["_oAcc", -1], ["_oShake", -1], ["_oSpeed", -1]];
        if (_oAcc >= 0) then {
            _unit setSkill ["aimingAccuracy", _oAcc];
            _unit setSkill ["aimingShake",    _oShake];
            _unit setSkill ["aimingSpeed",    _oSpeed];
        };
    };
};

// ---------------------------------------------------------------------------
// STEP C — seek cover (only on foot, rate-limited, probabilistic)
// ---------------------------------------------------------------------------
if (isNull objectParent _unit) then {
    private _coverCd = _unit getVariable ["A3A_suppCoverCd", 0];
    if (time >= _coverCd && {random 1 < (missionNamespace getVariable ["A3U_supp_coverChance", 0.5])}) then {
        _unit setVariable ["A3A_suppCoverCd", time + 20];   // don't re-issue cover moves constantly
        // forced = true -> relaxed combat/range path in unitGetToCover
        [_unit, _firer, true] spawn A3A_fnc_unitGetToCover;
    };
};

// ---------------------------------------------------------------------------
// STEP D — self-smoke when confidence is low and exposed
// ---------------------------------------------------------------------------
if (_conf < 0.35 && {isNull objectParent _unit}) then {
    private _smokeCd = _unit getVariable ["A3A_suppSmokeCd", 0];
    if (time >= _smokeCd && {random 1 < (missionNamespace getVariable ["A3U_supp_smokeChance", 0.25])}) then {
        _unit setVariable ["A3A_suppSmokeCd", time + (missionNamespace getVariable ["A3U_supp_smokeCooldown", 30])];
        private _threat = if (!isNull _firer) then {_firer} else {_unit findNearestEnemy _unit};
        if (!isNull _threat) then {
            // chargeWithSmoke handles its own magazine/visibility/cooldown checks.
            // _helped = _unit so the unit smokes to conceal itself from the threat.
            [_unit, _unit, _threat] spawn A3A_fnc_chargeWithSmoke;
        };
    };
};
