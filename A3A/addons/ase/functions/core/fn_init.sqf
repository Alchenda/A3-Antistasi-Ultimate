#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_init
    Builds the live ASE server state and restores saved data. Server only.
    Called from the CBA_EVENT_SERVER_INIT_DONE handler (fn_postInit) when the master switch is on:
    at that point zones, garrisons and the upstream save are fully loaded.

    State layout (A3U_ASE_state, server-local, never broadcast) - see docs/ase/DESIGN.md section 4:
      schemaVersion, worldName,
      regions        HASHMAP id -> region record (A3U_ASE_fnc_regionDefaults)
      markerRegion   HASHMAP marker -> region id          (rebuilt each session)
      anchors        HASHMAP region id -> centre position (rebuilt each session)
      globalDomains  ARRAY 5 numbers      globalDoctrine ARRAY 5 ints
      hqSearch       HASHMAP "occ"/"inv" -> [centreXY, radius, weight]
      wStart         ARRAY [occ, inv] campaign-start infrastructure weight (0 = not yet computed)
      incidents, bodies, activeResponses   bounded transient buffers (not saved)
      responseCount  running id for activeResponses
      ambushLog / ambushCells / baseHits   incident detector scratch state (not saved)
      fps / baseQRF                        performance tier and auto-QRF cooldowns (not saved)
      hqRaidAt       HASHMAP "occ"/"inv" -> serverTime when rung 5 is usable again (not saved)
      bodies         quiet-kill bodies [body, side, pos, killTime, killer, deferred] (not saved, D-8)
      townGunfire    HASHMAP town -> serverTime of its last GUNFIRE_TOWN (throttle)
      policeSweeps   HASHMAP police response name -> "escalated" / "quiet" once judged
      bodiesFound / bodiesLost   counters for the dump
      lastTick       serverTime of the previous ASE tick (decay dt)
      activeResponses entry: [id, rung, regionId, side, pos, ref, endTime, budgetHold]
*/

if (!isServer) exitWith { Error("Server-only function miscalled") };
if (ASE_READY) exitWith { Warning("ASE init called twice - ignored") };

private _t0 = diag_tickTime;

(call A3U_ASE_fnc_regionBuild) params ["_regions", "_markerRegion", "_anchors"];

private _state = createHashMapFromArray [
    ["schemaVersion", ASE_SCHEMA_VERSION],
    ["worldName", toLower worldName],
    ["regions", _regions],
    ["markerRegion", _markerRegion],
    ["anchors", _anchors],
    ["globalDomains", [0, 0, 0, 0, 0]],
    ["globalDoctrine", [0, 0, 0, 0, 0]],
    ["hqSearch", createHashMapFromArray [["occ", [[0, 0], 0, 0]], ["inv", [[0, 0], 0, 0]]]],
    ["wStart", [0, 0]],
    ["incidents", []],
    ["bodies", []],
    ["activeResponses", []],
    ["responseCount", 0],
    ["ambushLog", []],
    ["ambushCells", createHashMap],
    ["baseHits", createHashMap],
    ["hqRaidAt", createHashMap],
    ["townGunfire", createHashMap],
    ["policeSweeps", createHashMap],
    ["bodiesFound", 0],
    ["bodiesLost", 0],
    ["fps", [60, createHashMap, 0, -1e6, 60]],  // [server EMA, HC owner -> [EMA, t], tier, tierSince, effective]
    ["baseQRF", createHashMap],                 // marker -> serverTime the auto-QRF cooldown ends
    ["llm", createHashMapFromArray [["pending", createHashMap], ["calls", []], ["last", createHashMap]]],   // advisor (not saved)
    ["lastTick", serverTime]
];

A3U_ASE_state = _state;

// ---------------------------------------------------------------- restore saved data
// The blob is tested via the global: referencing an undefined local (e.g. `[_blob]` when the
// getVariable returned nil) raises "Undefined variable in expression" in an array literal.
private _migration = if (isNil "A3U_ASE_loadedBlob") then { ["fresh", nil] } else { [A3U_ASE_loadedBlob] call A3U_ASE_fnc_migrate };
_migration params ["_status", "_migrated"];

switch (_status) do {
    case "fresh": {
        Info("ASE: no saved ASE data (new campaign or pre-ASE save) - starting from defaults");
    };
    case "ok": {
        [_migrated] call A3U_ASE_fnc_applySaved;
    };
    default {
        // "newer" / "invalid": run on defaults but keep the original blob so the next save
        // writes it back verbatim (D-11) - a downgrade never destroys newer ASE data.
        A3U_ASE_preservedBlob = A3U_ASE_loadedBlob;
        Error_1("ASE: saved ASE data unusable (%1) - running on defaults; original data preserved in the save but ASE progress this session will NOT be saved",_status);
    };
};

// HEAT tiers are not saved: re-derive them from the (restored) heat, then publish the lockdown list.
{ _y set ["tier", [_y get "heat"] call A3U_ASE_fnc_heatTierOf] } forEach _regions;
if (ASE_FLAG("A3U_ASE_heat")) then { call A3U_ASE_fnc_publishLockdown };

// Regional budgets: set wStart on first sight of the campaign (even with budgets off, so it is the
// true start weight), compute caps, and mark the support spends made before ASE started as seen.
[0, false] call A3U_ASE_fnc_budgetTick;
[true] call A3U_ASE_fnc_budgetSync;

// Doctrine levels are saved: publish them for spawn-side code (server and headless clients).
_state set ["globalDoctrineSince", [-1e6, -1e6, -1e6, -1e6, -1e6]];
_state set ["doctrineCd", createHashMap];
call A3U_ASE_fnc_doctrinePublish;
call A3U_ASE_fnc_perfPublish;

Info_2("ASE initialised in %1 ms (%2 regions)",round ((diag_tickTime - _t0) * 1000),count _regions);

[ASE_EVENT_STATEREADY, [_status]] call FUNCMAIN(triggerLocalEvent);
