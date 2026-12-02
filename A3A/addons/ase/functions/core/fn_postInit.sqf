#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_postInit
    Runs on every machine at CBA postInit, i.e. before the mission's initServer.sqf, so the
    handlers below are in place before A3A_fnc_loadServer raises CBA_EVENT_SERVER_GAME_LOAD.

    Server:
      - GAME_LOAD / GAME_SAVE handlers are ALWAYS registered, even with ASE disabled. With ASE
        off they only pass the saved ASE blob through untouched, so toggling ASE off and saving
        never destroys ASE campaign data. They do not affect gameplay.
      - SERVER_INIT_DONE: builds the live state and starts the ASE handlers (startSystems),
        only if the ASE master switch is on.
    Headless clients: the SPAWN_LOCATION handler for doctrine detachments (locations they spawn
      raise the event locally) and the FPS sampler. Both check the master switch themselves.
    Players: nothing (ladder police routines arrive by remoteExec).
*/

if (!isServer && { !hasInterface }) exitWith {
    [CBA_EVENT_SERVER_SPAWN_LOCATION, { _this call A3U_ASE_fnc_onLocationSpawn }] call FUNCMAIN(addEventHandler);
    [{ call A3U_ASE_fnc_fpsSample }, [], ASE_FPS_PERIOD] call CBA_fnc_waitAndExecute;     // reports to the server
};
if (!isServer) exitWith {};

[CBA_EVENT_SERVER_GAME_LOAD, { _this call A3U_ASE_fnc_onGameLoad }] call FUNCMAIN(addEventHandler);
[CBA_EVENT_SERVER_GAME_SAVE, { _this call A3U_ASE_fnc_onGameSave }] call FUNCMAIN(addEventHandler);

[CBA_EVENT_SERVER_INIT_DONE, {
    if (!ASE_MASTER) exitWith { Info("ASE disabled (A3U_ASE_enabled = false) - upstream behaviour") };
    call A3U_ASE_fnc_init;
    call A3U_ASE_fnc_startSystems;
}] call FUNCMAIN(addEventHandler);
