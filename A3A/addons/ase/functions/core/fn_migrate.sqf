#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_migrate
    Classifies a saved ASE blob and upgrades it to ASE_SCHEMA_VERSION. Never throws.

    Params: 0 blob <ANY> (nil for new campaigns and pre-ASE saves)
    Returns: [status, payload]
      ["fresh",   nil]      no ASE data: start from defaults
      ["ok",      HASHMAP]  payload at the current schema version
      ["newer",   nil]      schemaVersion > ASE_SCHEMA_VERSION (save from a newer ASE)
      ["invalid", nil]      wrong type / missing or bad schemaVersion

    Adding schema v2: bump ASE_SCHEMA_VERSION in script_component.hpp and add a
    `case 1: { ...transform _blob to v2...; _blob set ["schemaVersion", 2] };` step below.
*/

if (_this isEqualTo [] || { isNil { _this select 0 } }) exitWith { ["fresh", nil] };
private _blob = _this select 0;

if !(_blob isEqualType createHashMap) exitWith {
    Error_1("ASE: saved data is a %1 not a HASHMAP",typeName _blob);
    ["invalid", nil]
};

private _version = _blob getOrDefault ["schemaVersion", -1];
if !(_version isEqualType 0) exitWith {
    Error_1("ASE: saved schemaVersion is not a number (%1)",_version);
    ["invalid", nil]
};
if (_version > ASE_SCHEMA_VERSION) exitWith {
    Error_2("ASE: saved schemaVersion %1 is newer than this build (%2)",_version,ASE_SCHEMA_VERSION);
    ["newer", nil]
};
if (_version < 1) exitWith {
    Error_1("ASE: saved schemaVersion %1 is invalid",_version);
    ["invalid", nil]
};

// Work on a copy: the loaded blob may be read-only (plugin data is compileFinal'd on save).
private _work = +_blob;

while { (_work get "schemaVersion") < ASE_SCHEMA_VERSION } do {
    private _from = _work get "schemaVersion";
    switch (_from) do {
        // case 1: { ...v1 -> v2...; _work set ["schemaVersion", 2] };
        default {
            Error_1("ASE: no migration step from schemaVersion %1",_from);
            _work set ["schemaVersion", 1e6];   // force exit; handled below
        };
    };
};

if ((_work get "schemaVersion") != ASE_SCHEMA_VERSION) exitWith { ["invalid", nil] };

if (_version != ASE_SCHEMA_VERSION) then {
    Info_2("ASE: migrated saved data from schema %1 to %2",_version,ASE_SCHEMA_VERSION);
};

["ok", _work]
