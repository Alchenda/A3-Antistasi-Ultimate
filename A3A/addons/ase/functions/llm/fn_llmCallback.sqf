#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_llmCallback
    ExtensionCallback mission event handler (registered by A3U_ASE_fnc_llmInit). Server.
      "ase_llm" "result" ["<id>", "<choice>", "<confidence>", "<rank csv>"]
      "ase_llm" "error"  ["<id>", "<reason>"]
    Anything malformed falls back to the deterministic plan through A3U_ASE_fnc_llmResolve.
*/

params ["_name", "_function", "_data"];
if (_name isNotEqualTo "ase_llm") exitWith {};
private _arr = if (_data isEqualType "" && { (_data select [0, 1]) == "[" }) then { parseSimpleArray _data } else { [] };
if !(_arr isEqualType [] && { count _arr >= 2 } && { (_arr select 0) isEqualType "" }) exitWith {
    Warning_1("ASE LLM: malformed callback %1 ignored",_function);
};
private _id = _arr select 0;
switch (_function) do {
    case "result": { [_id, _arr param [1, ""], "", _arr param [2, ""]] call A3U_ASE_fnc_llmResolve };
    case "error":  { [_id, "", "error: " + str (_arr param [1, ""])] call A3U_ASE_fnc_llmResolve };
    default        { [_id, "", "unknown callback " + _function] call A3U_ASE_fnc_llmResolve };
};
