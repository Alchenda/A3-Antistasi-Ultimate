#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_doctrineAt
    Doctrine levels for a marker on ANY machine (server or headless client), from the published
    map (A3U_ASE_fnc_doctrinePublish). [0,0,0,0,0] while ASE or the domains flag is off.

    Params:  0 _marker <STRING> marker name, or "#global"
    Returns: <ARRAY> [air, logistics, base, coin, asym]
*/

params [["_marker", "", [""]]];
if (!ASE_FLAG("A3U_ASE_domains")) exitWith { [0, 0, 0, 0, 0] };
+((missionNamespace getVariable ["A3U_ASE_doctrinePub", createHashMap]) getOrDefault [_marker, [0, 0, 0, 0, 0]])
