#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_llmResolve
    Ends a pending advisor request and dispatches the response. Server.
    The choice is validated here, against what the deterministic planner allowed:
      - it must be one of the request's option ids ("r<rung>");
      - if it is not the default, its cost must still be affordable now: the defence pool, and
        with budgets on the region ledger plus this response's own hold.
    Otherwise (timeout, error, invalid or unaffordable choice) the reserved default is dispatched.
    A reply for an id that is no longer pending (late, after the timeout) is dropped.

    Params: 0 _id <STRING>  1 _choice <STRING> option id or ""  2 _reason <STRING> why there is no choice
            3 _confidence <STRING>
*/

params ["_id", ["_choice", ""], ["_reason", ""], ["_confidence", ""]];
if (!ASE_READY) exitWith {};
private _pending = (ASE_STATE get "llm") get "pending";
if !(_id in _pending) exitWith { ASE_LOG_1("ASE LLM: late or unknown reply %1 dropped",_id) };
(_pending deleteAt _id) params ["_entry", "_record", "_options", "_default"];
_record params ["", "_type", "", "_side", "", "", "_regionId"];

private _rung = _default;
if (_choice isNotEqualTo "") then {
    private _i = _options findIf { format ["r%1", _x select 0] == _choice };
    if (_i == -1) exitWith { _reason = format ["choice %1 is not an option", _choice] };
    (_options select _i) params ["_r", "_c"];
    if (_r == _default) exitWith { _reason = "agrees" };
    private _pool = missionNamespace getVariable [["A3A_resourcesDefenceInv", "A3A_resourcesDefenceOcc"] select (_side == Occupants), 0];
    private _ledger = if (ASE_FLAG("A3U_ASE_budgets")) then { ([_regionId, _side] call A3U_ASE_fnc_budgetAvailable) + (_entry select 7) } else { 1e9 };
    if (_c > _pool || { _c > _ledger }) exitWith { _reason = format ["choice %1 no longer affordable", _choice] };
    _rung = _r;
    _reason = "chosen";
    _entry set [1, _r];
    _entry set [6, serverTime + (ASE_RUNG_DURATION select _r)];
    _entry set [7, _c max 0];
    private _region = (ASE_STATE get "regions") getOrDefault [_regionId, createHashMap];
    if ("cooldowns" in _region) then { (_region get "cooldowns") set [str _r, serverTime + (ASE_RUNG_COOLDOWN select _r)] };
};

private _why = [_reason, _reason + " " + _confidence] select (_confidence isNotEqualTo "");
Info_6("ASE LLM: %1 %2 in %3 -> r%4 (default r%5; %6)",_id,_type,_regionId,_rung,_default,_why);
(ASE_STATE get "llm") set ["lastDecision", [_id, _rung, _reason]];
// self-test only: the decision is checked without a running campaign to dispatch into
if (missionNamespace getVariable ["A3U_ASE_testNoDispatch", false]) exitWith {};
[_entry, _record] spawn A3U_ASE_fnc_dispatch;
