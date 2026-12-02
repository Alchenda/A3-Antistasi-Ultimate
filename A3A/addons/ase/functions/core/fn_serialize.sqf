#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_serialize
    Builds the persistent payload from the live state. Only saved fields are copied (deep copies,
    so the save never aliases live state). Transient data - cooldowns, incidents, tracked bodies,
    active responses, FPS, LLM - is deliberately discarded (DESIGN.md D-7, D-8).

    Base casualty entries are kept only when lossFrac >= 0.05 to keep the save small.

    Returns: <HASHMAP> payload with schemaVersion
*/

private _state = ASE_STATE;

private _regionsOut = createHashMap;
{
    private _baseOut = createHashMap;
    {
        if ((_y select 0) >= 0.05) then { _baseOut set [_x, [_y select 0, 0]] };   // timestamps are session-relative: reset
    } forEach (_y get "baseDamage");

    _regionsOut set [_x, createHashMapFromArray [
        ["heat", _y get "heat"],
        ["budget", +(_y get "budget")],
        ["domains", +(_y get "domains")],
        ["doctrine", +(_y get "doctrine")],
        ["baseDamage", _baseOut]
    ]];
} forEach (_state get "regions");

private _hqOut = createHashMap;
{ _hqOut set [_x, +_y] } forEach (_state get "hqSearch");

createHashMapFromArray [
    ["schemaVersion", ASE_SCHEMA_VERSION],
    ["aseVersion", QUOTE(VERSION_FULL)],
    ["worldName", _state get "worldName"],
    ["regionIds", keys _regionsOut],
    ["wStart", +(_state get "wStart")],
    ["regions", _regionsOut],
    ["globalDomains", +(_state get "globalDomains")],
    ["globalDoctrine", +(_state get "globalDoctrine")],
    ["hqSearch", _hqOut]
]
