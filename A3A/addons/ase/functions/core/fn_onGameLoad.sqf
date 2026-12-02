#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onGameLoad
    CBA_EVENT_SERVER_GAME_LOAD handler (raised early in A3A_fnc_loadServer, before markers and
    garrisons are restored). Only stashes the raw ASE blob; it is migrated and applied later by
    A3U_ASE_fnc_init once regions exist. Registered regardless of the master switch.

    Params: 0 saveData <HASHMAP> plugin save data (an empty hashmap for pre-plugin saves)
*/

params [["_saveData", createHashMap, [createHashMap]]];

if !(ASE_SAVE_KEY in _saveData) exitWith {
    A3U_ASE_loadedBlob = nil;
    Info("ASE: save contains no ASE data");
};

// Keep a deep copy: fn_saveLoop compileFinal's the plugin hashmap, and a global holding a
// final hashmap can never be reassigned ("Attempt to override final function" in the RPT).
A3U_ASE_loadedBlob = ASE_COPY(_saveData get ASE_SAVE_KEY);
Info_1("ASE: found saved ASE data (type %1)",typeName A3U_ASE_loadedBlob);
