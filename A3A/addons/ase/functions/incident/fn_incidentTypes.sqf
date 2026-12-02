#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_incidentTypes
    The incident type table (DESIGN.md 4.1), cached in A3U_ASE_incidentTypes on first call.

    Returns: <HASHMAP> type -> [responseValue, heatBase, townContext]
      responseValue  weight of one severity-1 incident in the response score (5.3)
      heatBase       HEAT added by one severity-1 incident (used from Phase 3)
      townContext    true if the incident is policing business even outside a town area
*/

if (!isNil "A3U_ASE_incidentTypes") exitWith { A3U_ASE_incidentTypes };

A3U_ASE_incidentTypes = createHashMapFromArray [
    ["KILL_INF",     [1.0,  2,   false]],
    ["KILL_POLICE",  [1.5,  3,   true]],
    ["KILL_CIV",     [1.5,  4,   true]],
    ["KILL_VEH",     [2.0,  4,   false]],
    ["KILL_AIR",     [3.0,  6,   false]],
    ["CONVOY_HIT",   [3.0,  6,   false]],
    ["INFRA_LOST",   [4.0,  10,  false]],
    ["BASE_ASSAULT", [3.0,  8,   false]],
    ["AMBUSH",       [4.0,  10,  false]],
    ["EXPLOSIVE",    [2.0,  5,   false]],
    ["AIR_STRIKE",   [2.5,  5,   false]],
    ["GUNFIRE_TOWN", [0.5,  1,   true]],
    ["QUIET_KILL",   [0.0,  0.4, false]],
    ["BODY_FOUND",   [1.5,  3,   true]]
];
A3U_ASE_incidentTypes
