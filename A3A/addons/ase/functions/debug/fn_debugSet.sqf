#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_debugSet
    Dev/test tool: writes a value straight into the live ASE state (no side effects, no events).
    Used by the docs/ase/TESTING.md snippets, e.g. the save -> load round-trip test.

    Debug console (LOCAL EXEC is fine, it forwards itself to the server):
        ["heat",     "airport", 80]              call A3U_ASE_fnc_debugSet;
        ["budget",   "airport", [500, 0]]        call A3U_ASE_fnc_debugSet;
        ["domains",  "airport", [10,20,30,40,50]] call A3U_ASE_fnc_debugSet;
        ["doctrine", "airport", [1,2,3,0,1]]     call A3U_ASE_fnc_debugSet;
        ["baseDamage", "airport", ["outpost_3", 0.4]] call A3U_ASE_fnc_debugSet;
        ["hqSearch", "occ", [[4000,5000], 900, 3.5]] call A3U_ASE_fnc_debugSet;
        ["globalDomains", "", [1,2,3,4,5]]       call A3U_ASE_fnc_debugSet;
        ["wStart", "", [40, 12]]                 call A3U_ASE_fnc_debugSet;
        ["cooldowns", "*", 0]                    call A3U_ASE_fnc_debugSet;   // clear ladder cooldowns
    Region ids: see the dump (call A3U_ASE_fnc_debugDump); "*" applies to every region.

    Returns: <BOOL> true when applied
*/

if (count _this < 3 || { isNil { _this select 2 } }) exitWith { Warning("ASE debugSet: usage [field, target, value]"); false };
params [["_field", "", [""]], ["_target", "", [""]], "_value"];

if (!isServer) exitWith { _this remoteExec ["A3U_ASE_fnc_debugSet", 2]; true };
if (!ASE_READY) exitWith { Warning("ASE debugSet: state not initialised"); false };

private _state = ASE_STATE;

if (_field in ["globalDomains", "globalDoctrine", "wStart"]) exitWith {
    _state set [_field, +_value];
    if (_field isEqualTo "globalDoctrine") then { call A3U_ASE_fnc_doctrinePublish };
    Info_2("ASE debugSet: %1 = %2",_field,_value);
    true
};

if (_field isEqualTo "hqSearch") exitWith {
    (_state get "hqSearch") set [_target, +_value];
    Info_2("ASE debugSet: hqSearch %1 = %2",_target,_value);
    true
};

private _ids = if (_target isEqualTo "*") then { keys (_state get "regions") } else { [_target] };
private _done = 0;
{
    if !(_x in (_state get "regions")) then { Warning_1("ASE debugSet: unknown region %1",_x); continue };
    private _r = (_state get "regions") get _x;
    switch (_field) do {
        case "heat":       {
            _r set ["heat", (_value max 0) min 100];
            // the tier follows at once (normally the incident or the 60 s tick does this)
            [_x, [_r get "heat", _r getOrDefault ["tier", 0]] call A3U_ASE_fnc_heatTierOf] call A3U_ASE_fnc_heatSetTier;
        };
        case "budget";
        case "domains";
        case "doctrine":   { _r set [_field, +_value] };
        case "cooldowns":  { _r set ["cooldowns", createHashMap] };
        case "baseDamage": { (_r get "baseDamage") set [_value select 0, [_value select 1, serverTime]] };
        default            { Warning_1("ASE debugSet: unknown field %1",_field); _done = -1e6 };
    };
    _done = _done + 1;
} forEach _ids;

if (_field isEqualTo "doctrine") then { call A3U_ASE_fnc_doctrinePublish };
Info_3("ASE debugSet: %1 applied to %2 region(s) value %3",_field,_done max 0,_value);
_done > 0
