#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_regionDefaults
    Returns a fresh region record (hashmap) with default values.

    Params: 0 regionId <STRING>, 1 centre position <ARRAY>
    Saved fields:   heat, budget, domains, doctrine, baseDamage
    Transient:      id, pos, markers, tier, doctrineSince, cooldowns, budgetCap, budgetIncome,
                    budgetWeight (rebuilt / reset every session; tier is re-derived from the saved
                    heat at init, the budget* fields by A3U_ASE_fnc_budgetTick)
*/

params ["_id", "_pos"];

createHashMapFromArray [
    ["id", _id],
    ["pos", _pos],
    ["markers", []],
    ["heat", 0],
    ["tier", 0],                                // HEAT escalation tier 0..4 (A3U_ASE_fnc_heatTierOf)
    ["budget", [0, 0]],                         // [Occupants, Invaders] regional ledger
    ["budgetCap", [0, 0]],                      // ledger caps (transient)
    ["budgetIncome", [0, 0]],                   // ledger income per minute (transient)
    ["budgetWeight", [0, 0]],                   // infrastructure weight held (transient)
    ["domains", [0, 0, 0, 0, 0]],               // ASE_DOM_* scores
    ["doctrine", [0, 0, 0, 0, 0]],              // ASE_DOM_* levels 0..3
    ["doctrineSince", [-1e6, -1e6, -1e6, -1e6, -1e6]], // serverTime of last level change (dwell; none yet)
    ["baseDamage", createHashMap],              // marker -> [lossFrac, serverTimeOfLastUpdate]
    ["cooldowns", createHashMap]                // response rung -> serverTime when usable again
]
