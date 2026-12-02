#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_domainTick
    Domain decay and doctrine levels (DESIGN.md 5.6), in the 60 s ASE tick.

    - Decay: every region score x 2^(-dt / A3U_ASE_domainHalfLife). dt is capped at 120 s (D-33).
    - Global score per domain: the mean of the three highest region scores (D-51).
    - Levels: A3U_ASE_fnc_doctrineLevelOf (hysteresis). A region or the global doctrine must have
      held a domain's level for A3U_ASE_doctrineMinDwell minutes before that level changes again.
      A change is logged, raises ASE_EVENT_DOCTRINE [regionId or "global", domain, old, new], and
      republishes the doctrine map (A3U_ASE_fnc_doctrinePublish).
    - Counter-drone (Asymmetric L2) runs here too (A3U_ASE_fnc_counterDrone).

    Params: 0 _dt <NUMBER> seconds since the previous tick
*/

params [["_dt", 60]];
if (!ASE_FLAG("A3U_ASE_domains")) exitWith {};

private _state = ASE_STATE;
_dt = (_dt max 0) min 120;
private _f = 0.5 ^ (_dt / ((60 * (missionNamespace getVariable ["A3U_ASE_domainHalfLife", 90])) max 60));
private _now = serverTime;
private _dwell = 60 * (missionNamespace getVariable ["A3U_ASE_doctrineMinDwell", 10]);
private _names = ASE_DOM_NAMES;
private _changed = false;

private _fnc_update = {
    params ["_id", "_scores", "_levels", "_since"];
    {
        private _old = _levels select _forEachIndex;
        private _new = [_x, _old] call A3U_ASE_fnc_doctrineLevelOf;
        if (_new != _old && { _now - (_since select _forEachIndex) >= _dwell }) then {
            _levels set [_forEachIndex, _new];
            _since set [_forEachIndex, _now];
            _changed = true;
            private _dn = _names select _forEachIndex;
            Info_4("ASE doctrine: %1 %2 level %3 -> %4",_id,_dn,_old,_new);
            [ASE_EVENT_DOCTRINE, [_id, _forEachIndex, _old, _new]] call A3U_ASE_fnc_raise;
        };
    } forEach _scores;
};

private _all = [];
{
    private _scores = (_y get "domains") apply { _x * _f };
    _y set ["domains", _scores];
    _all pushBack _scores;
    [_x, _scores, _y get "doctrine", _y get "doctrineSince"] call _fnc_update;
} forEach (_state get "regions");

private _global = [];
for "_d" from 0 to ASE_DOM_COUNT - 1 do {
    private _col = _all apply { _x select _d };
    _col sort false;
    private _top = _col select [0, 3];
    _global pushBack ([0, (_top call BIS_fnc_arithmeticMean)] select (_top isNotEqualTo []));
};
_state set ["globalDomains", _global];
if !("globalDoctrineSince" in _state) then { _state set ["globalDoctrineSince", [0, 0, 0, 0, 0]] };
["global", _global, _state get "globalDoctrine", _state get "globalDoctrineSince"] call _fnc_update;

if (_changed) then { call A3U_ASE_fnc_doctrinePublish };
call A3U_ASE_fnc_counterDrone;
