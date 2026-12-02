#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_applySaved
    Copies a migrated (current-schema) payload into the live state, validating every field.
    A bad field is reset to its default with a Warning; it never aborts the whole load.
    Saved regions that no longer exist (map/override changed) are dropped and logged; regions
    without saved data keep their defaults.

    Params: 0 payload <HASHMAP> from A3U_ASE_fnc_migrate ("ok")
*/

params [["_payload", createHashMap, [createHashMap]]];

private _state = ASE_STATE;

// Numeric array of fixed length, each element clamped to [min,max]; returns default on mismatch.
private _fnc_numArray = {
    params ["_value", "_len", "_min", "_max", "_default", "_what"];
    if (!(_value isEqualType []) || { count _value != _len } || { (_value findIf { !(_x isEqualType 0) || { !finite _x } }) != -1 }) exitWith {
        Warning_2("ASE load: bad %1 (%2) - reset to default",_what,_value);
        +_default
    };
    _value apply { (_x max _min) min _max }
};

private _savedWorld = _payload getOrDefault ["worldName", ""];
if (_savedWorld isNotEqualTo (_state get "worldName")) then {
    Warning_2("ASE load: saved world %1 differs from %2 - loading region data by id anyway",_savedWorld,_state get "worldName");
};

// ---------------------------------------------------------------- regions
private _regions = _state get "regions";
private _savedRegions = _payload getOrDefault ["regions", createHashMap];
if !(_savedRegions isEqualType createHashMap) then {
    Warning("ASE load: regions field is not a hashmap - all regions reset");
    _savedRegions = createHashMap;
};

private _applied = 0;
{
    private _id = _x;
    private _saved = _y;
    if !(_id in _regions) then {
        Warning_1("ASE load: saved region %1 no longer exists - its data was dropped",_id);
        continue;
    };
    if !(_saved isEqualType createHashMap) then {
        Warning_1("ASE load: region %1 data malformed - defaults kept",_id);
        continue;
    };
    private _region = _regions get _id;

    private _heat = _saved getOrDefault ["heat", 0];
    if (!(_heat isEqualType 0) || { !finite _heat }) then { Warning_2("ASE load: bad heat for %1 (%2)",_id,_heat); _heat = 0 };
    _region set ["heat", (_heat max 0) min 100];

    _region set ["budget", [_saved getOrDefault ["budget", []], 2, 0, 1e7, [0, 0], "budget " + _id] call _fnc_numArray];
    _region set ["domains", [_saved getOrDefault ["domains", []], ASE_DOM_COUNT, 0, 100, [0, 0, 0, 0, 0], "domains " + _id] call _fnc_numArray];
    _region set ["doctrine", ([_saved getOrDefault ["doctrine", []], ASE_DOM_COUNT, 0, 3, [0, 0, 0, 0, 0], "doctrine " + _id] call _fnc_numArray) apply { round _x }];

    private _baseOut = _region get "baseDamage";
    private _baseIn = _saved getOrDefault ["baseDamage", createHashMap];
    if (_baseIn isEqualType createHashMap) then {
        private _markerRegion = _state get "markerRegion";
        {
            if ((_markerRegion getOrDefault [_x, ""]) isEqualTo _id && { _y isEqualTypeParams [0, 0] }) then {
                _baseOut set [_x, [((_y select 0) max 0) min 1, serverTime]];
            };
        } forEach _baseIn;
    };
    _applied = _applied + 1;
} forEach _savedRegions;

// ---------------------------------------------------------------- globals
_state set ["globalDomains", [_payload getOrDefault ["globalDomains", []], ASE_DOM_COUNT, 0, 100, [0, 0, 0, 0, 0], "globalDomains"] call _fnc_numArray];
_state set ["globalDoctrine", ([_payload getOrDefault ["globalDoctrine", []], ASE_DOM_COUNT, 0, 3, [0, 0, 0, 0, 0], "globalDoctrine"] call _fnc_numArray) apply { round _x }];
_state set ["wStart", [_payload getOrDefault ["wStart", []], 2, 0, 1e6, [0, 0], "wStart"] call _fnc_numArray];

private _hqIn = _payload getOrDefault ["hqSearch", createHashMap];
private _hq = _state get "hqSearch";
if (_hqIn isEqualType createHashMap) then {
    {
        if (_x in _hqIn) then {
            private _entry = _hqIn get _x;
            if (_entry isEqualTypeParams [[], 0, 0] && { (_entry select 0) isEqualTypeParams [0, 0] }) then {
                _hq set [_x, +_entry];
            } else {
                Warning_1("ASE load: bad hqSearch entry for %1 - reset",_x);
            };
        };
    } forEach ["occ", "inv"];
};

Info_3("ASE load: restored %1 of %2 saved regions (schema %3)",_applied,count _savedRegions,_payload get "schemaVersion");
