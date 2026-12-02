#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onGameSave
    CBA_EVENT_SERVER_GAME_SAVE handler. Writes exactly one key, ASE_SAVE_KEY, into the plugin
    save hashmap. Registered regardless of the master switch:

      - unreadable/newer data was loaded  -> write that original blob back verbatim (D-11)
      - ASE running                       -> write the serialised live state
      - ASE disabled, a blob was loaded   -> pass it through untouched
      - otherwise                         -> write nothing (save identical to upstream)

    Params: 0 saveData <HASHMAP>
*/

if !(_this isEqualTypeParams [createHashMap]) exitWith { Error("ASE: save event without a save hashmap") };
private _saveData = _this select 0;

// Globals are tested directly with isNil (they may legitimately be undefined).
if (!isNil "A3U_ASE_preservedBlob") exitWith {
    _saveData set [ASE_SAVE_KEY, ASE_COPY(A3U_ASE_preservedBlob)];   // copy: the save map is compileFinal'd afterwards
    Warning("ASE: wrote back preserved (unreadable) ASE data - this session's ASE state was not saved");
};

if (ASE_READY) exitWith {
    private _payload = call A3U_ASE_fnc_serialize;
    _saveData set [ASE_SAVE_KEY, _payload];
    ASE_LOG_1("ASE: saved state for %1 regions",count (_payload get "regions"));
};

if (!isNil "A3U_ASE_loadedBlob") then {
    _saveData set [ASE_SAVE_KEY, ASE_COPY(A3U_ASE_loadedBlob)];      // copy (see above)
    Info("ASE disabled: passed saved ASE data through unchanged");
};
