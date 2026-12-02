#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_llmRequest
    Offers a reserved ladder response to the LLM advisor (DESIGN.md 8, LLM.md). Server.
    The deterministic plan has already run and its default rung is reserved (cap, cooldown and
    ledger hold), so the advisor can only re-choose among the plan's legal options.

    Not offered (returns false, the caller dispatches the default at once) when: the llm flag is
    off; the extension or key is missing (A3U_ASE_fnc_llmInit); fewer than two options; the region
    was asked less than A3U_ASE_llmInterval minutes ago; A3U_ASE_llmMaxPerHour calls were made in
    the last hour; or the extension refuses the request ("busy", "nokey", ...).
    Otherwise the request is queued and the response waits for the reply or the timeout
    (A3U_ASE_llmTimeout seconds), whichever is first (A3U_ASE_fnc_llmResolve).

    Params:  0 _record  1 _options [[rung, cost], ...]  2 _default <NUMBER> rung  3 _entry activeResponses entry
    Returns: <BOOL> true if the advisor took over the dispatch
*/

params ["_record", "_options", "_default", "_entry"];
// Locked off for now (D-74): the Addon Options checkbox alone does nothing. To unlock, set
// A3U_ASE_llmUnlocked = true on the server (the self-test does), or change the default below.
if !(missionNamespace getVariable ["A3U_ASE_llmUnlocked", false]) exitWith { false };
if (!ASE_FLAG("A3U_ASE_llm")) exitWith { false };
_options = _options select { (_x select 0) in [1, 2, 3, 4] };
if (count _options < 2) exitWith { false };
if !(call A3U_ASE_fnc_llmInit) exitWith { false };

private _llm = ASE_STATE get "llm";
private _regionId = _record select 6;
private _now = serverTime;
private _calls = (_llm get "calls") select { _x > _now - 3600 };
_llm set ["calls", _calls];
if (count _calls >= (missionNamespace getVariable ["A3U_ASE_llmMaxPerHour", 12])) exitWith { ASE_LOG("ASE LLM: hourly limit reached - deterministic plan"); false };
if (_now < ((_llm get "last") getOrDefault [_regionId, -1e6]) + 60 * (missionNamespace getVariable ["A3U_ASE_llmInterval", 10])) exitWith { false };

private _id = format ["ase%1", _entry select 0];
private _timeout = missionNamespace getVariable ["A3U_ASE_llmTimeout", 8];
private _prompt = [_record, _options, _default] call A3U_ASE_fnc_llmPrompt;
private _res = ("ase_llm" callExtension ["request", [_id, missionNamespace getVariable ["A3U_ASE_llmModel", "openai/gpt-4o-mini"], round (_timeout * 1000), missionNamespace getVariable ["A3U_ASE_llmMaxTokens", 200], _prompt]]) param [0, ""];
if (_res isNotEqualTo "queued") exitWith {
    Info_2("ASE LLM: request %1 refused by the extension (%2) - deterministic plan",_id,_res);
    false
};

_calls pushBack _now;
(_llm get "last") set [_regionId, _now];
(_llm get "pending") set [_id, [_entry, _record, _options, _default]];
ASE_LOG_3("ASE LLM: %1 asked for region %2 (default r%3)",_id,_regionId,_default);
[{ [_this, "", "timeout"] call A3U_ASE_fnc_llmResolve }, _id, _timeout + 1] call CBA_fnc_waitAndExecute;
true
