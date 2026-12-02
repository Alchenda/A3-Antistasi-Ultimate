#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_startSystems
    Registers the ASE runtime handlers on the server, once per mission. Called from fn_postInit
    right after A3U_ASE_fnc_init, and only when the master switch is on. With ASE off none of
    these handlers exist (DESIGN.md section 7).

      - EntityKilled mission EH     -> A3U_ASE_fnc_onEntityKilled (kills -> incidents)
      - SERVER_MARKER_CHANGE        -> A3U_ASE_fnc_onMarkerChange (INFRA_LOST)
      - SERVER_AGGROUPDATE_DONE     -> A3U_ASE_fnc_tick (the single 60 s ASE tick)

    Every handler re-checks ASE_READY, so they are harmless if the state is ever missing.
*/

if (!isServer) exitWith { Error("Server-only function miscalled") };
if (!isNil "A3U_ASE_systemsStarted") exitWith { Warning("ASE systems already started - ignored") };
A3U_ASE_systemsStarted = true;

// EntityKilled fires on the server for every entity, including units local to headless
// clients, so incident capture needs no edit to the owner-local upstream Killed handlers (D-20).
A3U_ASE_ehEntityKilled = addMissionEventHandler ["EntityKilled", { _this call A3U_ASE_fnc_onEntityKilled }];

[CBA_EVENT_SERVER_MARKER_CHANGE, { _this call A3U_ASE_fnc_onMarkerChange }] call FUNCMAIN(addEventHandler);
[CBA_EVENT_SERVER_AGGROUPDATE_DONE, { call A3U_ASE_fnc_tick }] call FUNCMAIN(addEventHandler);

// Doctrine: spawn-time effects (detachments at locations, aircraft height, explosive watch).
// Headless clients register their own SPAWN_LOCATION handler in fn_postInit.
[CBA_EVENT_SERVER_SPAWN_LOCATION, { _this call A3U_ASE_fnc_onLocationSpawn }] call FUNCMAIN(addEventHandler);
[CBA_EVENT_SERVER_INIT_AI_VEHICLE, { _this call A3U_ASE_fnc_onAIVehicle }] call FUNCMAIN(addEventHandler);

// FPS sampler: self-rescheduling 5 s (idle while the perfPatrols flag is off). HCs start their own in fn_postInit.
[{ call A3U_ASE_fnc_fpsSample }, [], ASE_FPS_PERIOD] call CBA_fnc_waitAndExecute;

// Body discovery: self-rescheduling 10 s scan (idle while the stealth flag is off).
[{ call A3U_ASE_fnc_bodyScan }, [], ASE_BODYSCAN_PERIOD] call CBA_fnc_waitAndExecute;

private _ladder = ASE_FLAG("A3U_ASE_ladder");
Info_1("ASE systems started (response ladder enabled: %1)",_ladder);
