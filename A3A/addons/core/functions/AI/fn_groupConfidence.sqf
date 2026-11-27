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
_c = (_c + (time - _t) * (missionNamespace getVariable ["A3U_supp_confRecoverRate", 0.03])) min 1.0;

_group setVariable ["A3A_groupConfidence", _c];
_group setVariable ["A3A_confStamp", time];

_c
