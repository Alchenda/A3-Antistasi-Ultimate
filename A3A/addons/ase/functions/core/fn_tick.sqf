#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_tick
    The single periodic ASE tick, driven by CBA_EVENT_SERVER_AGGROUPDATE_DONE (upstream, every
    60 s, paused while no players are connected). No ASE loop owns time apart from this one.

    Phase 2: expires finished responses and trims the detector scratch state.
    Phase 3: HEAT decay, tiers, HQ search decay and the Hunt knowledge gain (A3U_ASE_fnc_heatTick).
    Phase 4: regional budgets - charge new support spends, then ledger income and caps.
    Phase 6: domain decay, doctrine levels and the counter-drone reveal (A3U_ASE_fnc_domainTick).
*/

if (!ASE_READY) exitWith {};
private _state = ASE_STATE;
private _now = serverTime;
private _dt = _now - (_state getOrDefault ["lastTick", _now - 60]);
_state set ["lastTick", _now];

[_dt] call A3U_ASE_fnc_heatTick;
if (ASE_FLAG("A3U_ASE_budgets")) then {
    call A3U_ASE_fnc_budgetSync;
    [_dt, true] call A3U_ASE_fnc_budgetTick;
};
[_dt] call A3U_ASE_fnc_domainTick;

// Responses past their end time free their per-region / global slot.
private _active = _state get "activeResponses";
private _expired = _active select { _x select 6 <= _now };
if (_expired isNotEqualTo []) then {
    _state set ["activeResponses", _active select { _x select 6 > _now }];
    ASE_LOG_1("ASE tick: %1 response(s) expired",count _expired);
};

// Detector scratch state: nothing older than 10 minutes is ever read.
private _horizon = _now - 600;
_state set ["ambushLog", (_state get "ambushLog") select { _x select 0 > _horizon }];
// (iterate over a key list: deleting from a hashmap while forEach-ing it is unsafe)
private _cells = _state get "ambushCells";
{ if ((_cells get _x) < _horizon) then { _cells deleteAt _x } } forEach (keys _cells);
private _gun = _state get "townGunfire";
{ if ((_gun get _x) < _horizon) then { _gun deleteAt _x } } forEach (keys _gun);
// baseHits: marker -> [kill times, last BASE_ASSAULT time]
private _hits = _state get "baseHits";
{
    private _entry = _hits get _x;
    private _recent = (_entry select 0) select { _x > _horizon };
    if (_recent isEqualTo [] && { (_entry select 1) < _horizon }) then { _hits deleteAt _x } else { _entry set [0, _recent] };
} forEach (keys _hits);
