#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_regionDefaults
    Returns a fresh region record (hashmap) with default values.

    Params: 0 regionId <STRING>, 1 centre position <ARRAY>
    Saved fields:   heat, budget, domains, doctrine, baseDamage
    Transient:      id, pos, markers, doctrineSince, cooldowns (rebuilt / reset every session)
*/

params ["_id", "_pos"];

createHashMapFromArray [
    ["id", _id],
    ["pos", _pos],
    ["markers", []],
    ["heat", 0],
    ["budget", [0, 0]],                         // [Occupants, Invaders] regional ledger
    ["domains", [0, 0, 0, 0, 0]],               // ASE_DOM_* scores
    ["doctrine", [0, 0, 0, 0, 0]],              // ASE_DOM_* levels 0..3
    ["doctrineSince", [0, 0, 0, 0, 0]],         // serverTime of last level change (hysteresis dwell)
    ["baseDamage", createHashMap],              // marker -> [lossFrac, serverTimeOfLastUpdate]
    ["cooldowns", createHashMap]                // response rung -> serverTime when usable again
]
