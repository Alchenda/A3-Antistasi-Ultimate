#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_reserveResponse
    Synchronously claims a ladder slot before the (scheduled) dispatch runs, so two incidents in
    the same frame cannot both pass the cooldown / cap checks. Sets the region cooldown for the
    rung and appends a placeholder to activeResponses.

    Params:  0 _record <ARRAY> incident record   1 _rung <NUMBER>
             2 _cost <NUMBER> optional planned cost, held against the region ledger until the
               dispatch has spent (A3U_ASE_fnc_budgetAvailable)
    Returns: <ARRAY> the activeResponses entry [id, rung, regionId, side, pos, ref, endTime, hold]
             (the same array object that is stored, so dispatch can update it in place)
*/

params ["_record", "_rung", ["_cost", 0]];
_record params ["", "_type", "_pos", "_side", "", "", "_regionId"];

private _state = ASE_STATE;
private _now = serverTime;
private _id = (_state get "responseCount") + 1;
_state set ["responseCount", _id];

private _region = (_state get "regions") getOrDefault [_regionId, createHashMap];
if ("cooldowns" in _region) then {
    (_region get "cooldowns") set [str _rung, _now + (ASE_RUNG_COOLDOWN select _rung)];
};

private _entry = [_id, _rung, _regionId, _side, _pos, "", _now + (ASE_RUNG_DURATION select _rung), _cost max 0];
(_state get "activeResponses") pushBack _entry;
_entry
