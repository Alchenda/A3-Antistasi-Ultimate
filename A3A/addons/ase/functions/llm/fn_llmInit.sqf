#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_llmInit
    Probes the ase_llm server extension once per mission, on first use (LLM.md). Server only.
      - DLL absent (callExtension returns ""): the advisor is off for the session, one Warning.
      - No API key configured (status "nokey"): off for the session, one Warning. Self-test models
        ("ase-test/...") are exempt, because the extension answers them locally.
      - Otherwise registers the ExtensionCallback handler (A3U_ASE_fnc_llmCallback).
    The key itself never passes through SQF.

    Returns: <BOOL> the advisor can be used
*/

if (!isNil "A3U_ASE_llmReady") exitWith { A3U_ASE_llmReady };
A3U_ASE_llmReady = false;

private _ver = ("ase_llm" callExtension ["version", []]) param [0, ""];
if (_ver isEqualTo "") exitWith {
    Warning("ASE LLM: the ase_llm extension is not loaded - advisor off for this session, the deterministic plan is used");
    false
};
private _status = ("ase_llm" callExtension ["status", []]) param [0, ""];
private _testModel = (missionNamespace getVariable ["A3U_ASE_llmModel", ""]) find "ase-test/" == 0;
if (_status isNotEqualTo "ok" && { !_testModel }) exitWith {
    Warning_1("ASE LLM: extension %1 has no API key (see docs/ase/LLM.md) - advisor off for this session",_ver);
    false
};

A3U_ASE_llmEH = addMissionEventHandler ["ExtensionCallback", { _this call A3U_ASE_fnc_llmCallback }];
A3U_ASE_llmReady = true;
Info_1("ASE LLM: extension %1 ready",_ver);
true
