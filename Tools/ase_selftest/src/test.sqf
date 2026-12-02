// ASE runtime self-test - dev tool, NOT part of the mod (lives in Tools/, never built into @A3A-Plus).
// Run via Tools/ase_selftest/run_selftest.ps1. Add a test block per ASE phase; keep it free of
// campaign saves (it runs at the setup screen and only touches ASE state).
ASET_pass = 0; ASET_fail = 0;
ASET_fnc_log = { diag_log text ("[ASETEST] " + _this) };
ASET_fnc_check = {
    params ["_name", "_cond"];
    if (_cond isEqualTo true) then { ASET_pass = ASET_pass + 1; ("PASS " + _name) call ASET_fnc_log }
    else { ASET_fail = ASET_fail + 1; ("FAIL " + _name + " -> " + str _cond) call ASET_fnc_log };
};
ASET_fnc_reset = { A3U_ASE_state = nil; A3U_ASE_loadedBlob = nil; A3U_ASE_preservedBlob = nil; };

"waiting for adminwait" call ASET_fnc_log;
waitUntil { sleep 1; !isNil "A3A_startupState" && { A3A_startupState isEqualTo "adminwait" } };
sleep 3;
"start" call ASET_fnc_log;
ASET_fnc_blobInfo = { if (isNil "A3U_ASE_loadedBlob") then { "loadedBlob=nil" } else { format ["loadedBlob v=%1", A3U_ASE_loadedBlob getOrDefault ["schemaVersion", "?"]] } };

// 1. master off -> no state, settings registered
["T01 master default off", (missionNamespace getVariable ["A3U_ASE_enabled", "unset"]) isEqualTo false] call ASET_fnc_check;
["T02 no state with master off", isNil "A3U_ASE_state"] call ASET_fnc_check;
["T03 settings registered (minRegions)", (missionNamespace getVariable ["A3U_ASE_minRegions", -1]) isEqualTo 2] call ASET_fnc_check;
["T04 functions exist", !isNil "A3U_ASE_fnc_init" && !isNil "A3U_ASE_fnc_debugDump" && !isNil "A3U_ASE_fnc_migrate"] call ASET_fnc_check;
["T05 raise is a no-op with master off", call { ["A3U_ASE_incident", []] call A3U_ASE_fnc_raise; true }] call ASET_fnc_check;

// 2. fresh init with master on
A3U_ASE_enabled = true;
call ASET_fnc_reset;
(call ASET_fnc_blobInfo) call ASET_fnc_log; call A3U_ASE_fnc_init;
private _st = A3U_ASE_state;
["T10 state built", !isNil "_st"] call ASET_fnc_check;
private _regions = _st get "regions";
private _ids = keys _regions;
format ["regions: %1", _ids] call ASET_fnc_log;
["T11 >= 2 regions", count _regions >= 2] call ASET_fnc_check;
private _all = (markersX - ["Synd_HQ"]);
_all = _all arrayIntersect _all;
private _unmapped = _all select { !(_x in (_st get "markerRegion")) };
["T12 every marker mapped", _unmapped isEqualTo []] call ASET_fnc_check;
private _sumMarkers = 0; { _sumMarkers = _sumMarkers + count (_y get "markers") } forEach _regions;
["T13 region marker lists cover the mapping", _sumMarkers == count (_st get "markerRegion")] call ASET_fnc_check;
private _ap = airportsX select 0;
["T14 airport anchors own region", ([_ap] call A3U_ASE_fnc_regionOf) isEqualTo _ap] call ASET_fnc_check;
["T15 regionOf position", ([markerPos _ap] call A3U_ASE_fnc_regionOf) isEqualTo _ap] call ASET_fnc_check;
["T16 regionOf object", ([petros] call A3U_ASE_fnc_regionOf) in _ids] call ASET_fnc_check;

// 3. debugSet + round trip through the real save/load handlers (incl. compileFinal like fn_saveLoop)
private _r0 = _ids select 0;
private _outpost = ((_regions get _r0) get "markers") select 0;
["heat", _r0, 80] call A3U_ASE_fnc_debugSet;
["budget", _r0, [500, 25]] call A3U_ASE_fnc_debugSet;
["domains", _r0, [10, 20, 30, 40, 50]] call A3U_ASE_fnc_debugSet;
["doctrine", _r0, [1, 2, 3, 0, 1]] call A3U_ASE_fnc_debugSet;
["baseDamage", _r0, [_outpost, 0.4]] call A3U_ASE_fnc_debugSet;
["hqSearch", "occ", [[4000, 5000], 900, 3.5]] call A3U_ASE_fnc_debugSet;
["globalDomains", "", [1, 2, 3, 4, 5]] call A3U_ASE_fnc_debugSet;
["wStart", "", [40, 12]] call A3U_ASE_fnc_debugSet;
["T20 debugSet heat", ((_regions get _r0) get "heat") == 80] call ASET_fnc_check;

private _sd = createHashMap;
[_sd] call A3U_ASE_fnc_onGameSave;
private _blob = _sd get "A3U_ASE_state";
["T21 save wrote key", !isNil "_blob"] call ASET_fnc_check;
["T22 payload schemaVersion 1", (_blob get "schemaVersion") isEqualTo 1] call ASET_fnc_check;
_sd = compileFinal _sd;
// persist through a real profile namespace write/read
missionProfileNamespace setVariable ["ASETEST_save", _sd];
private _sdBack = missionProfileNamespace getVariable "ASETEST_save";
missionProfileNamespace setVariable ["ASETEST_save", nil];

call ASET_fnc_reset;
[_sdBack] call A3U_ASE_fnc_onGameLoad;
["T23 load stashed blob", !isNil "A3U_ASE_loadedBlob"] call ASET_fnc_check;
(call ASET_fnc_blobInfo) call ASET_fnc_log; call A3U_ASE_fnc_init;
private _r = (A3U_ASE_state get "regions") get _r0;
["T24 heat round trip", (_r get "heat") == 80] call ASET_fnc_check;
["T25 budget round trip", (_r get "budget") isEqualTo [500, 25]] call ASET_fnc_check;
["T26 domains round trip", (_r get "domains") isEqualTo [10, 20, 30, 40, 50]] call ASET_fnc_check;
["T27 doctrine round trip", (_r get "doctrine") isEqualTo [1, 2, 3, 0, 1]] call ASET_fnc_check;
["T28 baseDamage round trip", (((_r get "baseDamage") getOrDefault [_outpost, [-1]]) select 0) == 0.4] call ASET_fnc_check;
["T29 hqSearch round trip", ((A3U_ASE_state get "hqSearch") get "occ") isEqualTo [[4000, 5000], 900, 3.5]] call ASET_fnc_check;
["T30 globalDomains round trip", (A3U_ASE_state get "globalDomains") isEqualTo [1, 2, 3, 4, 5]] call ASET_fnc_check;
["T31 wStart round trip", (A3U_ASE_state get "wStart") isEqualTo [40, 12]] call ASET_fnc_check;
["T32 transient reset (cooldowns empty)", count (_r get "cooldowns") == 0] call ASET_fnc_check;
// second save after load must still work (loaded blob was final/read-only)
private _sd2 = createHashMap;
[_sd2] call A3U_ASE_fnc_onGameSave;
["T33 re-save after load", ((_sd2 get "A3U_ASE_state") get "regions") isEqualType createHashMap] call ASET_fnc_check;
_sd2 = compileFinal _sd2;
["heat", _r0, 10] call A3U_ASE_fnc_debugSet;
["T34 live state still mutable after save map finalised", (((A3U_ASE_state get "regions") get _r0) get "heat") == 10] call ASET_fnc_check;
["T35 finalised save kept old value", ((((_sd2 get "A3U_ASE_state") get "regions") get _r0) get "heat") == 80] call ASET_fnc_check;
A3U_ASE_loadedBlob = nil;
["T36 loadedBlob reassignable (not final)", isNil "A3U_ASE_loadedBlob"] call ASET_fnc_check;

// 4. migrate classification
["T40 nil -> fresh", ([nil] call A3U_ASE_fnc_migrate) select 0 isEqualTo "fresh"] call ASET_fnc_check;
["T41 number -> invalid", ([5] call A3U_ASE_fnc_migrate) select 0 isEqualTo "invalid"] call ASET_fnc_check;
["T42 newer -> newer", ([createHashMapFromArray [["schemaVersion", 99]]] call A3U_ASE_fnc_migrate) select 0 isEqualTo "newer"] call ASET_fnc_check;
["T43 string version -> invalid", ([createHashMapFromArray [["schemaVersion", "1"]]] call A3U_ASE_fnc_migrate) select 0 isEqualTo "invalid"] call ASET_fnc_check;
["T44 missing version -> invalid", ([createHashMap] call A3U_ASE_fnc_migrate) select 0 isEqualTo "invalid"] call ASET_fnc_check;

// 5. pre-ASE save (plugin map without our key)
call ASET_fnc_reset;
[createHashMap] call A3U_ASE_fnc_onGameLoad;
(call ASET_fnc_blobInfo) call ASET_fnc_log; call A3U_ASE_fnc_init;
["T50 pre-ASE save -> defaults", ((A3U_ASE_state get "regions") get _r0) get "heat" == 0] call ASET_fnc_check;
private _sd3 = createHashMap; [_sd3] call A3U_ASE_fnc_onGameSave;
["T51 pre-ASE save then save writes state", !isNil { _sd3 get "A3U_ASE_state" }] call ASET_fnc_check;

// 6. newer schema: defaults + preserved verbatim
call ASET_fnc_reset;
private _future = createHashMapFromArray [["schemaVersion", 99], ["futureField", [1, 2, 3]]];
[createHashMapFromArray [["A3U_ASE_state", _future]]] call A3U_ASE_fnc_onGameLoad;
(call ASET_fnc_blobInfo) call ASET_fnc_log; call A3U_ASE_fnc_init;
["T60 newer -> running on defaults", !isNil "A3U_ASE_state" && { ((A3U_ASE_state get "regions") get _r0) get "heat" == 0 }] call ASET_fnc_check;
["T61 newer -> blob preserved", !isNil "A3U_ASE_preservedBlob"] call ASET_fnc_check;
private _sd4 = createHashMap; [_sd4] call A3U_ASE_fnc_onGameSave;
["T62 newer blob written back verbatim", (_sd4 get "A3U_ASE_state") isEqualTo _future] call ASET_fnc_check;

// 7. garbage fields -> per-field defaults, no abort
call ASET_fnc_reset;
private _bad = createHashMapFromArray [
    ["schemaVersion", 1], ["worldName", "notthismap"],
    ["regions", createHashMapFromArray [
        [_r0, createHashMapFromArray [["heat", "abc"], ["budget", [1]], ["domains", [1,2,3,4,5,6]], ["doctrine", [9,9,9,9,9]], ["baseDamage", 7]]],
        ["no_such_region", createHashMapFromArray [["heat", 50]]]
    ]],
    ["globalDomains", "x"], ["hqSearch", createHashMapFromArray [["occ", "bad"]]]
];
[createHashMapFromArray [["A3U_ASE_state", _bad]]] call A3U_ASE_fnc_onGameLoad;
(call ASET_fnc_blobInfo) call ASET_fnc_log; call A3U_ASE_fnc_init;
_r = (A3U_ASE_state get "regions") get _r0;
["T70 bad heat -> 0", (_r get "heat") == 0] call ASET_fnc_check;
["T71 bad budget -> default", (_r get "budget") isEqualTo [0, 0]] call ASET_fnc_check;
["T72 bad domains length -> default", (_r get "domains") isEqualTo [0, 0, 0, 0, 0]] call ASET_fnc_check;
["T73 doctrine clamped to 3", (_r get "doctrine") isEqualTo [3, 3, 3, 3, 3]] call ASET_fnc_check;
["T74 unknown region dropped", !("no_such_region" in (A3U_ASE_state get "regions"))] call ASET_fnc_check;
["T75 bad globalDomains -> default", (A3U_ASE_state get "globalDomains") isEqualTo [0, 0, 0, 0, 0]] call ASET_fnc_check;

// 8. master off passthrough
call ASET_fnc_reset;
A3U_ASE_enabled = false;
[createHashMapFromArray [["A3U_ASE_state", _blob]]] call A3U_ASE_fnc_onGameLoad;
private _sd5 = createHashMap; [_sd5] call A3U_ASE_fnc_onGameSave;
["T80 master off passes blob through", (_sd5 get "A3U_ASE_state") isEqualTo _blob] call ASET_fnc_check;
call ASET_fnc_reset;
private _sd6 = createHashMap; [_sd6] call A3U_ASE_fnc_onGameSave;
["T81 master off + no blob writes nothing", count _sd6 == 0] call ASET_fnc_check;

// 9. event bus + dump
A3U_ASE_enabled = true;
(call ASET_fnc_blobInfo) call ASET_fnc_log; call A3U_ASE_fnc_init;
ASET_got = false;
private _id = ["A3U_ASE_incident", { ASET_got = _this }] call CBA_fnc_addEventHandler;
["A3U_ASE_incident", ["TEST", [1,2,0]]] call A3U_ASE_fnc_raise;
["T90 raise delivers local event", ASET_got isEqualTo ["TEST", [1,2,0]]] call ASET_fnc_check;
["A3U_ASE_incident", _id] call CBA_fnc_removeEventHandler;
private _dump = call A3U_ASE_fnc_debugDump;
["T91 debugDump returns text", _dump isEqualType "" && { count _dump > 100 }] call ASET_fnc_check;

// ===================================================================== Phase 2: incidents + ladder
// Detection runs with the ladder OFF (nothing is dispatched at the setup screen); the planner is
// pure and tested directly. Dispatch itself needs a running campaign (TESTING.md checklist).
// HEAT is off here so the Phase 2 expectations are HEAT-neutral; Phase 3 tests it below.
A3U_ASE_ladder = false;
A3U_ASE_heat = false;
A3U_ASE_budgets = false;
A3U_ASE_stealth = false;
private _st2 = A3U_ASE_state;
private _clearInc = { _st2 set ["incidents", []] };
private _lastInc = { private _l = _st2 get "incidents"; _l param [count _l - 1, []] };
["T100 incident table has 14 types", count (call A3U_ASE_fnc_incidentTypes) == 14] call ASET_fnc_check;

call _clearInc;
private _rec = ["KILL_INF", [3000, 3000, 0], Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident;
["T101 incident recorded", count _rec == 9 && { count (_st2 get "incidents") == 1 } && { (_rec select 6) isNotEqualTo "" }] call ASET_fnc_check;
["T102 unknown type rejected", (["NOPE", [1, 1], Occupants, 1] call A3U_ASE_fnc_reportIncident) isEqualTo []] call ASET_fnc_check;
["T103 rebel side rejected", (["KILL_INF", [1, 1], teamPlayer, 1] call A3U_ASE_fnc_reportIncident) isEqualTo []] call ASET_fnc_check;
for "_i" from 1 to 60 do { ["KILL_INF", [100, 100], Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident };
["T104 incident buffer capped at 50", count (_st2 get "incidents") == 50] call ASET_fnc_check;
ASET_got = [];
_id = ["A3U_ASE_incident", { ASET_got = _this }] call CBA_fnc_addEventHandler;
_rec = ["KILL_VEH", [200, 200], Invaders, 9, "test"] call A3U_ASE_fnc_reportIncident;
["T105 incident event carries the record (sev clamped to 5)", (ASET_got isEqualTo [_rec]) && { (_rec select 4) == 5 }] call ASET_fnc_check;
["A3U_ASE_incident", _id] call CBA_fnc_removeEventHandler;

// ambush heuristic
call _clearInc;
private _ap = [5000, 5000];
private _a1 = [_ap, Occupants, false] call A3U_ASE_fnc_ambushCheck;
private _a2 = [_ap vectorAdd [20, 0], Occupants, false] call A3U_ASE_fnc_ambushCheck;
private _a3 = [_ap vectorAdd [0, 30], Occupants, false] call A3U_ASE_fnc_ambushCheck;
["T110 3 transit losses -> AMBUSH on the 3rd", !_a1 && !_a2 && _a3 && { ((_st2 get "incidents") findIf { _x select 1 == "AMBUSH" }) != -1 }] call ASET_fnc_check;
["T111 same cell debounced", !([_ap, Occupants, false] call A3U_ASE_fnc_ambushCheck)] call ASET_fnc_check;
private _bp = [8000, 8000];
["KILL_INF", _bp, Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident;   // prior contact
sleep 1.5;
[_bp, Occupants, false] call A3U_ASE_fnc_ambushCheck; [_bp, Occupants, false] call A3U_ASE_fnc_ambushCheck;
["T112 prior contact -> no ambush", !([_bp, Occupants, false] call A3U_ASE_fnc_ambushCheck)] call ASET_fnc_check;
private _cp = [11000, 11000];
[_cp, Invaders, true] call A3U_ASE_fnc_ambushCheck;
["T113 2 vehicle losses -> AMBUSH", [_cp, Invaders, true] call A3U_ASE_fnc_ambushCheck] call ASET_fnc_check;
["T114 1 inf + other side do not cluster", !([[14000, 14000], Occupants, false] call A3U_ASE_fnc_ambushCheck) && { !([[14000, 14010], Invaders, false] call A3U_ASE_fnc_ambushCheck) }] call ASET_fnc_check;

// base assault
private _baseM = ((outposts + airportsX + milbases) select { sidesX getVariable [_x, sideUnknown] in [Occupants, Invaders] }) param [0, ""];
if (_baseM isEqualTo "") then { "T120 SKIPPED - no enemy base marker" call ASET_fnc_log } else {
    private _bs = sidesX getVariable _baseM;
    call _clearInc;
    private _b1 = [_baseM, _bs] call A3U_ASE_fnc_baseAssaultCheck;
    private _b2 = [_baseM, _bs] call A3U_ASE_fnc_baseAssaultCheck;
    private _b3 = [_baseM, _bs] call A3U_ASE_fnc_baseAssaultCheck;
    ["T120 3 garrison losses -> BASE_ASSAULT", !_b1 && !_b2 && _b3 && { ((call _lastInc) select 1) == "BASE_ASSAULT" }] call ASET_fnc_check;
    ["T121 base assault debounced", !([_baseM, _bs] call A3U_ASE_fnc_baseAssaultCheck)] call ASET_fnc_check;
    ["T122 wrong side ignored", !([_baseM, teamPlayer] call A3U_ASE_fnc_baseAssaultCheck)] call ASET_fnc_check;
};
private _town = citiesX param [0, ""];
["T123 town is not a base", _town isEqualTo "" || { !([_town, Occupants] call A3U_ASE_fnc_baseAssaultCheck) }] call ASET_fnc_check;

// marker change
call _clearInc;
private _air = airportsX select 0;
[_air, teamPlayer, Occupants] call A3U_ASE_fnc_onMarkerChange;
private _last = (_st2 get "incidents") param [0, []];
["T130 rebels take airport -> INFRA_LOST sev 1.5", (_last param [1, ""]) == "INFRA_LOST" && { (_last select 4) == 1.5 } && { (_last select 3) == Occupants }] call ASET_fnc_check;
[_air, Occupants, teamPlayer] call A3U_ASE_fnc_onMarkerChange;
["T131 enemy retakes -> no incident", count (_st2 get "incidents") == 1] call ASET_fnc_check;

// planner
private _savedPool = missionNamespace getVariable ["A3A_resourcesDefenceOcc", nil];
private _savedStrikes = missionNamespace getVariable ["A3A_supportStrikes", nil];
A3A_resourcesDefenceOcc = 100000;
A3A_supportStrikes = [];
A3U_ASE_maxConcurrent = 4;
_st2 set ["activeResponses", []];
{ _y set ["cooldowns", createHashMap] } forEach (_st2 get "regions");
private _pp = [2000, 26000];   // remote corner: no friendly support marker within 1 km on Altis
call _clearInc;
_rec = ["KILL_INF", _pp, Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident;
private _plan = [_rec] call A3U_ASE_fnc_planResponse;
format ["plan single kill: %1", _plan] call ASET_fnc_log;
["T140 single kill in the wild -> rung 0", (_plan select 0) == 0 && { (_plan select 2) == "below threshold" }] call ASET_fnc_check;
for "_i" from 1 to 9 do { ["KILL_VEH", _pp, Occupants, 2, "test"] call A3U_ASE_fnc_reportIncident };
_rec = call _lastInc;
_plan = [_rec] call A3U_ASE_fnc_planResponse;
format ["plan 9 vehicles: %1", _plan] call ASET_fnc_log;
["T141 heavy pressure -> rung 4 with options 4..2", (_plan select 0) == 4 && { ((_plan select 3) apply { _x select 0 }) isEqualTo [4, 3, 2] }] call ASET_fnc_check;
private _entry = [_rec, 4] call A3U_ASE_fnc_reserveResponse;
_plan = [_rec] call A3U_ASE_fnc_planResponse;
["T142 rung 4 on cooldown + region cap -> rung 3", (_plan select 0) == 3 && { count (_st2 get "activeResponses") == 1 }] call ASET_fnc_check;
_entry set [6, serverTime - 1];
call A3U_ASE_fnc_tick;
["T146 tick expires finished responses", (_st2 get "activeResponses") isEqualTo []] call ASET_fnc_check;
{ _y set ["cooldowns", createHashMap] } forEach (_st2 get "regions");
A3U_ASE_maxConcurrent = 0;
_plan = [_rec] call A3U_ASE_fnc_planResponse;
["T143 global cap -> rung 0", (_plan select 0) == 0 && { (_plan select 2) find "global cap" != -1 }] call ASET_fnc_check;
A3U_ASE_maxConcurrent = 4;
A3A_supportStrikes = [[Occupants, "TROOPS", _pp vectorAdd [100, 0], time + 600, 600, 200]];
_plan = [_rec] call A3U_ASE_fnc_planResponse;
["T144 upstream TROOPS strike near -> no rung >= 2", (_plan select 0) == 0 && { (_plan select 2) find "upstream QRF" != -1 }] call ASET_fnc_check;
A3A_supportStrikes = [];
A3A_resourcesDefenceOcc = 0;
_plan = [_rec] call A3U_ASE_fnc_planResponse;
["T145 empty defence pool -> unaffordable", (_plan select 0) == 0 && { (_plan select 2) find "unaffordable" != -1 }] call ASET_fnc_check;
A3A_resourcesDefenceOcc = 100000;
private _townOcc = citiesX select { sidesX getVariable [_x, sideUnknown] == Occupants };
if (_townOcc isEqualTo []) then { "T147 SKIPPED - no occupant town" call ASET_fnc_log } else {
    call _clearInc;
    _rec = ["KILL_CIV", markerPos (_townOcc select 0), Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident;
    _plan = [_rec] call A3U_ASE_fnc_planResponse;
    format ["plan civ kill in town: %1", _plan] call ASET_fnc_log;
    ["T147 civilian killed in town -> police (rung 1)", (_plan select 0) == 1] call ASET_fnc_check;
    A3U_ASE_police = false;
    _plan = [_rec] call A3U_ASE_fnc_planResponse;
    ["T148 police flag off -> no rung 1", (_plan select 0) == 0] call ASET_fnc_check;
    A3U_ASE_police = true;
};
A3U_ASE_responseSensitivity = 3;
call _clearInc;
_rec = ["KILL_INF", _pp, Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident;
["KILL_INF", _pp, Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident;
_rec = call _lastInc;
_plan = [_rec] call A3U_ASE_fnc_planResponse;
["T149 sensitivity 3: 2 kills -> rung 2", (_plan select 0) == 2] call ASET_fnc_check;
A3U_ASE_responseSensitivity = 1;

// kill classification (direct call) and the real EntityKilled path
call _clearInc;
private _grpR = createGroup [teamPlayer, true];
private _rebel = _grpR createUnit ["I_G_Soldier_F", [3000, 3000, 0], [], 0, "NONE"];
private _grpO = createGroup [Occupants, true];
private _occ = _grpO createUnit ["B_Soldier_F", [3010, 3000, 0], [], 0, "NONE"];
[_occ, _rebel, _rebel] call A3U_ASE_fnc_onEntityKilled;
_last = (_st2 get "incidents") param [0, []];
["T150 rebel kills soldier -> KILL_INF", (_last param [1, ""]) == "KILL_INF" && { (_last select 3) == Occupants }] call ASET_fnc_check;
_occ setVariable ["unitPrefix", "police"];
[_occ, _rebel, _rebel] call A3U_ASE_fnc_onEntityKilled;
["T151 police unit -> KILL_POLICE", ((call _lastInc) select 1) == "KILL_POLICE"] call ASET_fnc_check;
private _n = count (_st2 get "incidents");
[_occ, _occ, _occ] call A3U_ASE_fnc_onEntityKilled;
["T152 non-rebel killer ignored", count (_st2 get "incidents") == _n] call ASET_fnc_check;
// the infantry kills above would be "prior contact" for the ambush rule once serverTime moves on
_st2 set ["incidents", []];
private _veh = createVehicle ["B_MRAP_01_F", [3050, 3000, 0], [], 0, "NONE"];
_veh setVariable ["ownerSide", Occupants];
[_veh, _rebel, _rebel] call A3U_ASE_fnc_onEntityKilled;
["T153 enemy vehicle -> KILL_VEH", ((call _lastInc) select 1) == "KILL_VEH"] call ASET_fnc_check;
_veh setVariable ["A3U_ASE_convoy", true];
[_veh, _rebel, _rebel] call A3U_ASE_fnc_onEntityKilled;
// (the 2nd vehicle loss at the same spot within the window also raises an AMBUSH right after)
private _tail = ((_st2 get "incidents") select [count (_st2 get "incidents") - 2, 2]) apply { _x select 1 };
["T154 convoy vehicle -> CONVOY_HIT (+ 2-vehicle AMBUSH)", _tail isEqualTo ["CONVOY_HIT", "AMBUSH"]] call ASET_fnc_check;
_veh setVariable ["ownerSide", nil];
_n = count (_st2 get "incidents");
[_veh, _rebel, _rebel] call A3U_ASE_fnc_onEntityKilled;
["T155 non-Antistasi vehicle ignored", count (_st2 get "incidents") == _n] call ASET_fnc_check;
if (_townOcc isNotEqualTo []) then {
    private _civ = (createGroup [civilian, true]) createUnit ["C_man_1", markerPos (_townOcc select 0), [], 0, "NONE"];
    [_civ, _rebel, _rebel] call A3U_ASE_fnc_onEntityKilled;
    ["T156 civilian -> KILL_CIV for the town owner", ((call _lastInc) select 1) == "KILL_CIV" && { ((call _lastInc) select 3) == Occupants }] call ASET_fnc_check;
    deleteVehicle _civ;
};
call A3U_ASE_fnc_startSystems;
["T157 startSystems registered", !isNil "A3U_ASE_systemsStarted" && { !isNil "A3U_ASE_ehEntityKilled" }] call ASET_fnc_check;
call A3U_ASE_fnc_startSystems;   // second call must only warn
call _clearInc;
private _occ2 = _grpO createUnit ["B_Soldier_F", [3020, 3000, 0], [], 0, "NONE"];
_occ2 setDamage [1, true, _rebel, _rebel];
sleep 1;
_last = (_st2 get "incidents") param [0, []];
format ["EntityKilled path incident: %1", _last] call ASET_fnc_log;
["T158 real EntityKilled -> KILL_INF incident", (_last param [1, ""]) == "KILL_INF"] call ASET_fnc_check;
{ deleteVehicle _x } forEach [_rebel, _occ, _occ2, _veh];

if (isNil "_savedPool") then { A3A_resourcesDefenceOcc = nil } else { A3A_resourcesDefenceOcc = _savedPool };
if (isNil "_savedStrikes") then { A3A_supportStrikes = nil } else { A3A_supportStrikes = _savedStrikes };
A3U_ASE_ladder = true;

// ===================================================================== Phase 3: HEAT, tiers, HQ search, rung 5
A3U_ASE_ladder = false;
A3U_ASE_heat = true;
A3U_ASE_budgets = false;
A3U_ASE_heatGain = 1;
A3U_ASE_heatHalfLife = 30;
private _st3 = A3U_ASE_state;
private _regs3 = _st3 get "regions";
{ _y set ["heat", 0]; _y set ["tier", 0] } forEach _regs3;
_st3 set ["incidents", []];
_st3 set ["activeResponses", []];
{ _y set ["cooldowns", createHashMap] } forEach _regs3;

private _tiers = [[0], [20], [79.9], [80], [77, 4], [74, 4], [16, 1], [14, 1]] apply { _x call A3U_ASE_fnc_heatTierOf };
format ["tiers: %1", _tiers] call ASET_fnc_log;
["T200 tier thresholds and hysteresis", _tiers isEqualTo [0, 1, 3, 4, 4, 3, 1, 0]] call ASET_fnc_check;

private _hp = [2000, 26000];
private _hr = [_hp] call A3U_ASE_fnc_regionOf;
private _hreg = _regs3 get _hr;
["KILL_VEH", _hp, Occupants, 2, "test"] call A3U_ASE_fnc_reportIncident;
["T201 KILL_VEH sev 2 adds 8 HEAT", (_hreg get "heat") == 8] call ASET_fnc_check;
A3U_ASE_heatGain = 2;
["KILL_VEH", _hp, Occupants, 2, "test"] call A3U_ASE_fnc_reportIncident;
["T202 heatGain 2 doubles it (8 + 16)", (_hreg get "heat") == 24 && { (_hreg get "tier") == 1 }] call ASET_fnc_check;
A3U_ASE_heatGain = 1;

ASET_tierEv = [];
_id = ["A3U_ASE_heatTier", { ASET_tierEv pushBack _this }] call CBA_fnc_addEventHandler;
for "_i" from 1 to 5 do { ["KILL_VEH", _hp, Occupants, 2, "test"] call A3U_ASE_fnc_reportIncident };   // 24 + 40 = 64
["A3U_ASE_heatTier", _id] call CBA_fnc_removeEventHandler;
format ["tier events: %1", ASET_tierEv] call ASET_fnc_log;
["T203 rising to Lockdown raises tier events 1->2->3", (_hreg get "tier") == 3 && { (ASET_tierEv apply { _x select 2 }) isEqualTo [2, 3] }] call ASET_fnc_check;
private _lock = missionNamespace getVariable ["A3U_ASE_lockdownMarkers", []];
["T204 Lockdown publishes the region markers", (_hreg get "markers") isNotEqualTo [] && { ((_hreg get "markers") - _lock) isEqualTo [] }] call ASET_fnc_check;

["heat", _hr, 80] call A3U_ASE_fnc_debugSet;
["T205 debugSet heat 80 -> Hunt at once", (_hreg get "tier") == 4] call ASET_fnc_check;
A3U_ASE_heatHalfLife = 1;
[60] call A3U_ASE_fnc_heatTick;
["T206 one half-life halves HEAT and drops the tier (80 -> 40 = Targeted)", abs ((_hreg get "heat") - 40) < 0.01 && { (_hreg get "tier") == 2 }] call ASET_fnc_check;
["T207 leaving Lockdown withdraws the markers", (((_hreg get "markers") arrayIntersect (missionNamespace getVariable ["A3U_ASE_lockdownMarkers", []])) isEqualTo [])] call ASET_fnc_check;
[100000] call A3U_ASE_fnc_heatTick;
["T208 decay dt capped at 120 s (40 -> 10)", abs ((_hreg get "heat") - 10) < 0.01] call ASET_fnc_check;
A3U_ASE_heatHalfLife = 30;

// HQ search and Hunt
private _savedHQ = markerPos "Synd_HQ";
private _savedInfo = [missionNamespace getVariable ["A3A_curHQInfoOcc", -1], missionNamespace getVariable ["A3A_curHQInfoInv", -1]];
(_st3 get "hqSearch") set ["occ", [[0, 0], 0, 0]];
_st3 set ["incidents", []];
for "_i" from 1 to 4 do { ["KILL_INF", _hp, Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident };
((_st3 get "hqSearch") get "occ") params ["_c", "_rad", "_w"];
format ["hqSearch occ after 4 kills: %1 %2 %3", _c, _rad, _w] call ASET_fnc_log;
["T210 HQ search centres on incidents (w 2 r 4243)", (_c isEqualTo _hp) && { abs (_w - 2) < 0.001 } && { abs (_rad - 6000 / sqrt 2) < 1 }] call ASET_fnc_check;
["KILL_INF", _hp vectorAdd [1000, 0], Occupants, 2, "test"] call A3U_ASE_fnc_reportIncident;
((_st3 get "hqSearch") get "occ") params ["_c2", "_rad2", "_w2"];
["T211 weighted centroid moves and radius shrinks", abs ((_c2 select 0) - 2333.33) < 0.1 && { _rad2 < _rad }] call ASET_fnc_check;
["T212 the other side search is untouched", (((_st3 get "hqSearch") get "inv") select 2) == 0] call ASET_fnc_check;

"Synd_HQ" setMarkerPos (_c2 vectorAdd [200, 0]);
A3A_curHQInfoOcc = 0;
["heat", _hr, 85] call A3U_ASE_fnc_debugSet;
private _hrC = [_c2] call A3U_ASE_fnc_regionOf;
if (_hrC isNotEqualTo _hr) then { ["heat", _hrC, 85] call A3U_ASE_fnc_debugSet };
[60] call A3U_ASE_fnc_heatTick;
format ["HQ knowledge after one Hunt minute: %1", A3A_curHQInfoOcc] call ASET_fnc_log;
["T213 Hunt + HQ inside the circle -> knowledge rises", A3A_curHQInfoOcc > 0.015 && { A3A_curHQInfoOcc < 0.02 }] call ASET_fnc_check;
A3A_curHQInfoOcc = 0;
"Synd_HQ" setMarkerPos (_c2 vectorAdd [20000, 0]);
[60] call A3U_ASE_fnc_heatTick;
["T214 HQ outside the circle -> no gain", A3A_curHQInfoOcc == 0] call ASET_fnc_check;
"Synd_HQ" setMarkerPos (_c2 vectorAdd [200, 0]);
{ ["heat", _x, 50] call A3U_ASE_fnc_debugSet } forEach [_hr, _hrC];
[60] call A3U_ASE_fnc_heatTick;
["T215 below Hunt -> no gain", A3A_curHQInfoOcc == 0] call ASET_fnc_check;

// planner tier rules
private _fnc_addRec = { params ["_t", "_p", "_s", "_sev"]; private _r = [serverTime, _t, _p, Occupants, _sev, ((call A3U_ASE_fnc_incidentTypes) get _t) select 0, [_p] call A3U_ASE_fnc_regionOf, "test"]; (_st3 get "incidents") pushBack _r; _r };
private _savedPool3 = missionNamespace getVariable ["A3A_resourcesDefenceOcc", -1];
private _savedStrikes3 = missionNamespace getVariable ["A3A_supportStrikes", -1];
A3A_resourcesDefenceOcc = 100000; A3A_supportStrikes = [];
_st3 set ["incidents", []];
{ ["heat", _x, 0] call A3U_ASE_fnc_debugSet } forEach [_hr, _hrC];
private _rr = [];
for "_i" from 1 to 9 do { _rr = ["KILL_VEH", _c2, Occupants, 2] call _fnc_addRec };
_plan = [_rr] call A3U_ASE_fnc_planResponse;
format ["plan tier 0 heavy: %1", _plan] call ASET_fnc_log;
["T220 tier 0 caps the ladder at rung 2", (_plan select 0) == 2 && { (_plan select 2) find "tier 0" != -1 }] call ASET_fnc_check;
A3U_ASE_heat = false;
_plan = [_rr] call A3U_ASE_fnc_planResponse;
["T221 HEAT off -> no tier cap (Phase 2 behaviour)", (_plan select 0) == 4] call ASET_fnc_check;
A3U_ASE_heat = true;
["heat", [_c2] call A3U_ASE_fnc_regionOf, 39] call A3U_ASE_fnc_debugSet;
private _s39 = ([_rr] call A3U_ASE_fnc_planResponse) select 1;
["heat", [_c2] call A3U_ASE_fnc_regionOf, 40] call A3U_ASE_fnc_debugSet;
private _s40 = ([_rr] call A3U_ASE_fnc_planResponse) select 1;
format ["score tier1 %1 tier2 %2 ratio %3", _s39, _s40, _s40 / _s39] call ASET_fnc_log;
["T222 Targeted (tier 2) multiplies the score by 1.25", abs (_s40 / _s39 - 1.25 * 1.40 / 1.39) < 0.001] call ASET_fnc_check;

if (_townOcc isNotEqualTo []) then {
    private _tp = markerPos (_townOcc select 0);
    private _tr = [_tp] call A3U_ASE_fnc_regionOf;
    _st3 set ["incidents", []];
    ["heat", _tr, 0] call A3U_ASE_fnc_debugSet;
    private _trec = ["GUNFIRE_TOWN", _tp, Occupants, 0.2] call _fnc_addRec;
    private _p0 = [_trec] call A3U_ASE_fnc_planResponse;
    ["heat", _tr, 25] call A3U_ASE_fnc_debugSet;
    private _p1 = [_trec] call A3U_ASE_fnc_planResponse;
    format ["town gunfire tier0 %1 tier1 %2", _p0, _p1] call ASET_fnc_log;
    ["T223 Alert: a minor town incident still gets police", (_p0 select 0) == 0 && { (_p1 select 0) == 1 }] call ASET_fnc_check;
    ["heat", _tr, 0] call A3U_ASE_fnc_debugSet;
};

// rung 5
_st3 set ["incidents", []];
_st3 set ["hqRaidAt", createHashMap];
"Synd_HQ" setMarkerPos (_c2 vectorAdd [200, 0]);
A3A_curHQInfoOcc = 0.1;
private _rc = [_c2] call A3U_ASE_fnc_regionOf;
["heat", _rc, 90] call A3U_ASE_fnc_debugSet;
for "_i" from 1 to 9 do { _rr = ["KILL_VEH", _c2, Occupants, 2] call _fnc_addRec };
_plan = [_rr] call A3U_ASE_fnc_planResponse;
format ["plan Hunt: %1", _plan] call ASET_fnc_log;
["T230 Hunt + HQ in circle -> rung 5 offered first", (_plan select 0) == 5 && { ((_plan select 3) select 0) isEqualTo [5, 0] } && { count (_plan select 3) > 1 }] call ASET_fnc_check;
[_rr] call A3U_ASE_fnc_rungHQRaid;
["T231 rung 5 sets upstream HQ knowledge to 1", A3A_curHQInfoOcc == 1] call ASET_fnc_check;
A3A_curHQInfoOcc = 0.1;
_plan = [_rr] call A3U_ASE_fnc_planResponse;
["T232 rung 5 on its 60 min cooldown -> normal rung", (_plan select 0) == 4] call ASET_fnc_check;
_st3 set ["hqRaidAt", createHashMap];
"Synd_HQ" setMarkerPos (_c2 vectorAdd [20000, 0]);
_plan = [_rr] call A3U_ASE_fnc_planResponse;
["T233 HQ outside the search circle -> no rung 5", (_plan select 0) == 4] call ASET_fnc_check;
"Synd_HQ" setMarkerPos (_c2 vectorAdd [200, 0]);
A3A_curHQInfoOcc = 1;
_plan = [_rr] call A3U_ASE_fnc_planResponse;
["T234 HQ already known -> no rung 5", (_plan select 0) == 4] call ASET_fnc_check;

// persistence: tier re-derived from saved heat
["heat", _rc, 65] call A3U_ASE_fnc_debugSet;
private _sd7 = createHashMap; [_sd7] call A3U_ASE_fnc_onGameSave;
call ASET_fnc_reset;
[_sd7] call A3U_ASE_fnc_onGameLoad;
call A3U_ASE_fnc_init;
private _rl = (A3U_ASE_state get "regions") get _rc;
["T240 after save/load heat 65 -> tier 3 and lockdown published", (_rl get "heat") == 65 && { (_rl get "tier") == 3 } && { ((_rl get "markers") - (missionNamespace getVariable ["A3U_ASE_lockdownMarkers", []])) isEqualTo [] }] call ASET_fnc_check;
["T241 HQ search survives save/load", (((A3U_ASE_state get "hqSearch") get "occ") select 2) > 0] call ASET_fnc_check;

// restore
"Synd_HQ" setMarkerPos _savedHQ;
if ((_savedInfo select 0) isEqualTo -1) then { A3A_curHQInfoOcc = nil } else { A3A_curHQInfoOcc = _savedInfo select 0 };
if ((_savedInfo select 1) isEqualTo -1) then { A3A_curHQInfoInv = nil } else { A3A_curHQInfoInv = _savedInfo select 1 };
if (_savedPool3 isEqualTo -1) then { A3A_resourcesDefenceOcc = nil } else { A3A_resourcesDefenceOcc = _savedPool3 };
if (_savedStrikes3 isEqualTo -1) then { A3A_supportStrikes = nil } else { A3A_supportStrikes = _savedStrikes3 };
missionNamespace setVariable ["A3U_ASE_lockdownMarkers", nil, true]; A3U_ASE_lockdownSent = nil;
A3U_ASE_ladder = true;

// ===================================================================== Phase 4: regional budgets + spendMul
A3U_ASE_ladder = false;
A3U_ASE_heat = false;
A3U_ASE_budgets = true;
A3U_ASE_budgetIncomeMul = 1; A3U_ASE_budgetCapMul = 1; A3U_ASE_budgetMulMin = 0.5; A3U_ASE_budgetMulMax = 1.2;
private _st4 = A3U_ASE_state;
private _regs4 = _st4 get "regions";
private _saved4 = ["A3A_balanceResourceRate", "aggressionOccupants", "A3A_resourcesDefenceOcc", "A3A_supportStrikes", "A3A_supportSpends", "A3A_balanceVehicleCost", "gameMode", "A3A_invaderBalanceMul", "aggressionInvaders", "A3A_supportMarkerTypes", "A3A_resourcesDefenceInv"] apply { [_x, missionNamespace getVariable [_x, "ASET_nil"]] };
A3A_balanceResourceRate = 100; aggressionOccupants = 20; A3A_balanceVehicleCost = 110;
// campaign-start globals that do not exist yet at the setup screen
if (isNil "gameMode") then { gameMode = 1 };
if (isNil "A3A_invaderBalanceMul") then { A3A_invaderBalanceMul = 10 };
if (isNil "aggressionInvaders") then { aggressionInvaders = 0 };
if (isNil "A3A_resourcesDefenceInv") then { A3A_resourcesDefenceInv = 0 };
A3A_resourcesDefenceOcc = 100000; A3A_supportStrikes = []; A3A_supportSpends = [];
_st4 set ["incidents", []]; _st4 set ["activeResponses", []];
{ _y set ["cooldowns", createHashMap] } forEach _regs4;
private _fnc_addRec4 = { params ["_t", "_p", "_sev"]; private _r = [serverTime, _t, _p, Occupants, _sev, ((call A3U_ASE_fnc_incidentTypes) get _t) select 0, [_p] call A3U_ASE_fnc_regionOf, "test"]; (A3U_ASE_state get "incidents") pushBack _r; _r };

["T300 budget functions and settings", !isNil "A3U_ASE_fnc_spendMul" && { !isNil "A3U_ASE_fnc_budgetTick" } && { (missionNamespace getVariable ["A3U_ASE_budgetMulMax", -1]) == 1.2 }] call ASET_fnc_check;

// weights
(call A3U_ASE_fnc_budgetWeights) params ["_wReg", "_wTot"];
private _wt = { if (_this in airportsX) exitWith {8}; if (_this in milbases) exitWith {6}; if (_this in seaports) exitWith {4}; if (_this in outposts || _this in resourcesX || _this in factories) exitWith {2}; 0 };
private _expOcc = 0; { if (sidesX getVariable [_x, sideUnknown] == Occupants) then { _expOcc = _expOcc + (_x call _wt) } } forEach (markersX - ["Synd_HQ"]);
format ["weights total %1 expected occ %2", _wTot, _expOcc] call ASET_fnc_log;
["T301 infrastructure weights (8/6/4/2) summed per side", (_wTot select 0) == _expOcc && { count _wReg == count _regs4 }] call ASET_fnc_check;

// income formula
private _hasAp = -1 != airportsX findIf { sidesX getVariable [_x, sideUnknown] == Occupants };
private _expInc = ([1.1, 0.6] select (gameMode != 1)) * 10 * ([0.6, 1] select _hasAp);
private _inc = [Occupants] call A3U_ASE_fnc_budgetIncome;
format ["income occ %1 expected %2", _inc, _expInc] call ASET_fnc_log;
["T302 nominal income mirrors aggressionUpdateLoop", abs (_inc - _expInc) < 0.001] call ASET_fnc_check;

// fresh start: wStart set, every ledger 70% of its cap
_st4 set ["wStart", [0, 0]];
{ _y set ["budget", [0, 0]] } forEach _regs4;
[0, false] call A3U_ASE_fnc_budgetTick;
private _rB = "";
{ if ((_y get "budgetWeight") select 0 > 0) exitWith { _rB = _x } } forEach _regs4;
private _regB = _regs4 get _rB;
private _relB = 2 min (((_regB get "budgetWeight") select 0) * (count _regs4) / ((_st4 get "wStart") select 0));
private _capB = _inc * _relB * 100;
format ["region %1 weight %2 rel %3 cap %4 ledger %5", _rB, _regB get "budgetWeight", _relB, _regB get "budgetCap", _regB get "budget"] call ASET_fnc_log;
["T303 fresh campaign: wStart = current weight, ledger = 70% of cap", ((_st4 get "wStart") select 0) == (_wTot select 0) && { abs (((_regB get "budgetCap") select 0) - _capB) < 0.01 } && { abs (((_regB get "budget") select 0) - 0.7 * _capB) < 0.01 }] call ASET_fnc_check;

// accrual, dt cap, clamp to cap
_regB set ["budget", [0, 0]];
[60, true] call A3U_ASE_fnc_budgetTick;
private _l60 = (_regB get "budget") select 0;
_regB set ["budget", [0, 0]];
[600, true] call A3U_ASE_fnc_budgetTick;
private _l600 = (_regB get "budget") select 0;
_regB set ["budget", [1e6, 0]];
[60, true] call A3U_ASE_fnc_budgetTick;
format ["accrue 60s %1 600s %2 (inc/min %3) clamp %4", _l60, _l600, (_regB get "budgetIncome") select 0, (_regB get "budget") select 0] call ASET_fnc_log;
["T304 ledger accrues income x dt (capped at 120 s) and clamps to the cap", abs (_l60 - _inc * _relB) < 0.01 && { abs (_l600 - 2 * _inc * _relB) < 0.01 } && { abs (((_regB get "budget") select 0) - _capB) < 0.01 }] call ASET_fnc_check;
A3U_ASE_budgetIncomeMul = 2;
_regB set ["budget", [0, 0]];
[60, true] call A3U_ASE_fnc_budgetTick;
["T305 income multiplier", abs (((_regB get "budget") select 0) - 2 * _inc * _relB) < 0.01] call ASET_fnc_check;
A3U_ASE_budgetIncomeMul = 1;

// capture lowers the region's weight, income and cap
private _mB = ((_regB get "markers") select { sidesX getVariable [_x, sideUnknown] == Occupants && { (_x call _wt) > 0 } }) select 0;
private _capBefore = (_regB get "budgetCap") select 0;
sidesX setVariable [_mB, teamPlayer];
[60, true] call A3U_ASE_fnc_budgetTick;
private _capAfter = (_regB get "budgetCap") select 0;
format ["capture %1 (w %2): cap %3 -> %4 ledger %5", _mB, _mB call _wt, _capBefore, _capAfter, (_regB get "budget") select 0] call ASET_fnc_log;
["T306 rebel capture lowers income and cap; ledger cut to the new cap", _capAfter < _capBefore && { ((_regB get "budget") select 0) <= _capAfter + 0.01 }] call ASET_fnc_check;
sidesX setVariable [_mB, Occupants];
[0, false] call A3U_ASE_fnc_budgetTick;

// spends charged once, to the caller region, never below 0
private _pB = _regB get "pos";
_regB set ["budget", [100, 100]];
A3A_supportSpends pushBack [Occupants, _pB, _pB, 30, time];
A3A_supportSpends pushBack [Invaders, _pB, _pB, 10, time];
call A3U_ASE_fnc_budgetSync;
private _afterOne = +(_regB get "budget");
call A3U_ASE_fnc_budgetSync;
["T307 support spends charged once to the caller region", _afterOne isEqualTo [70, 90] && { (_regB get "budget") isEqualTo [70, 90] } && { (A3A_supportSpends findIf { count _x != 6 }) == -1 }] call ASET_fnc_check;
A3A_supportSpends pushBack [Occupants, _pB, _pB, 500, time];
call A3U_ASE_fnc_budgetSync;
["T308 ledger floor 0", ((_regB get "budget") select 0) == 0] call ASET_fnc_check;
_regB set ["budget", [100, 100]];
A3A_supportSpends pushBack [Occupants, _pB, _pB, 40, time];
[true] call A3U_ASE_fnc_budgetSync;
["T309 init marks old spends without charging", ((_regB get "budget") select 0) == 100 && { count (A3A_supportSpends select (count A3A_supportSpends - 1)) == 6 }] call ASET_fnc_check;
A3A_supportSpends = [];

// spendMul
private _cB = (_regB get "budgetCap") select 0;
_regB set ["budget", [0, 0]];   private _m0 = [Occupants, _pB] call A3U_ASE_fnc_spendMul;
_regB set ["budget", [_cB, 0]]; private _m1 = [Occupants, _pB] call A3U_ASE_fnc_spendMul;
_regB set ["budget", [0.7 * _cB, 0]]; private _m7 = [Occupants, _pB] call A3U_ASE_fnc_spendMul;
format ["spendMul empty %1 full %2 70pc %3", _m0, _m1, _m7] call ASET_fnc_log;
["T310 spendMul: empty 0.5, full 1.2, 70% ~1.0", abs (_m0 - 0.5) < 1e-6 && { abs (_m1 - 1.2) < 1e-6 } && { abs (_m7 - 0.99) < 1e-6 }] call ASET_fnc_check;
private _capsKeep = +(_regB get "budgetCap");
_regB set ["budgetCap", [0, 0]];
["T311 no enemy infrastructure in the region -> minimum", abs (([Occupants, _pB] call A3U_ASE_fnc_spendMul) - 0.5) < 1e-6] call ASET_fnc_check;
_regB set ["budgetCap", _capsKeep];
A3U_ASE_budgets = false;
private _mOff = [Occupants, _pB] call A3U_ASE_fnc_spendMul;
A3U_ASE_budgets = true;
A3U_ASE_enabled = false;
private _mMaster = [Occupants, _pB] call A3U_ASE_fnc_spendMul;
A3U_ASE_enabled = true;
["T312 spendMul is exactly 1 with budgets or master off; rebels/positions-less callers 1", _mOff isEqualTo 1 && { _mMaster isEqualTo 1 } && { ([teamPlayer, _pB] call A3U_ASE_fnc_spendMul) isEqualTo 1 } && { ([Occupants, "x"] call A3U_ASE_fnc_spendMul) isEqualTo 1 }] call ASET_fnc_check;

// the upstream hook in maxDefenceSpend
// supports are initialised at campaign start: stand in one support marker of region B (defMul 1)
if (isNil "A3A_supportMarkerTypes") then {
    private _mS = ((_regB get "markers") select { sidesX getVariable [_x, sideUnknown] == Occupants }) select 0;
    A3A_supportMarkerTypes = [[_mS, 0, 0, 1, 1]];
};
if (A3A_supportMarkerTypes isEqualTo []) then {
    "T313 skipped: no support markers" call ASET_fnc_log;
} else {
    private _mrk = ((A3A_supportMarkerTypes select { sidesX getVariable [_x select 0, sideUnknown] == Occupants }) param [0, [""]]) select 0;
    if (_mrk isEqualTo "") exitWith { "T313 skipped: no Occupant support marker" call ASET_fnc_log };
    private _rM = (A3U_ASE_state get "regions") get ([markerPos _mrk] call A3U_ASE_fnc_regionOf);
    private _cM = (_rM get "budgetCap") select 0;
    private _keepM = +(_rM get "budget");
    A3U_ASE_budgets = false;
    private _sOff = [Occupants, teamPlayer, _mrk] call A3A_fnc_maxDefenceSpend;
    A3U_ASE_budgets = true;
    _rM set ["budget", [0, 0]];
    private _sLow = [Occupants, teamPlayer, _mrk] call A3A_fnc_maxDefenceSpend;
    _rM set ["budget", [_cM, 0]];
    private _sHigh = [Occupants, teamPlayer, _mrk] call A3A_fnc_maxDefenceSpend;
    A3U_ASE_enabled = false;
    private _sMaster = [Occupants, teamPlayer, _mrk] call A3A_fnc_maxDefenceSpend;
    A3U_ASE_enabled = true;
    _rM set ["budget", _keepM];
    format ["maxDefenceSpend %1: off %2 drained %3 full %4 masterOff %5 (cap %6)", _mrk, _sOff, _sLow, _sHigh, _sMaster, _cM] call ASET_fnc_log;
    ["T313 maxDefenceSpend hook: drained x0.5, full x1.2, flags off unchanged",
        _sOff > 0 && { abs (_sLow / _sOff - 0.5) < 0.01 } && { _cM <= 0 || { abs (_sHigh / _sOff - 1.2) < 0.01 } } && { _sMaster == _sOff }] call ASET_fnc_check;
};

// planner: region budget gate and reservation holds
private _apB = _pB;
_st4 set ["incidents", []];
private _rr4 = [];
for "_i" from 1 to 9 do { _rr4 = ["KILL_VEH", _apB, 2] call _fnc_addRec4 };
_regB set ["budget", [0, 0]];
private _pl0 = [_rr4] call A3U_ASE_fnc_planResponse;
_regB set ["budget", [1e5, 0]];
private _pl1 = [_rr4] call A3U_ASE_fnc_planResponse;
A3U_ASE_budgets = false;
_regB set ["budget", [0, 0]];
private _plOff = [_rr4] call A3U_ASE_fnc_planResponse;
A3U_ASE_budgets = true;
format ["plan drained %1 funded %2 budgetsOff %3", _pl0, _pl1, _plOff] call ASET_fnc_log;
["T320 drained region refuses the ladder (region budget)", (_pl0 select 0) == 0 && { (_pl0 select 2) find "region budget" != -1 }] call ASET_fnc_check;
["T321 funded region -> rung 4; budgets off ignores the ledger", (_pl1 select 0) == 4 && { (_plOff select 0) == 4 }] call ASET_fnc_check;
_regB set ["budget", [400, 0]];
private _e4 = [_rr4, 2, 300] call A3U_ASE_fnc_reserveResponse;
private _av = [_rB, Occupants] call A3U_ASE_fnc_budgetAvailable;
private _plH = [_rr4] call A3U_ASE_fnc_planResponse;
_e4 set [7, 0];
private _av2 = [_rB, Occupants] call A3U_ASE_fnc_budgetAvailable;
format ["hold: avail %1 plan %2 released %3", _av, _plH, _av2] call ASET_fnc_log;
["T322 reserved response holds its cost until dispatched", _av == 100 && { (_plH select 0) == 0 } && { _av2 == 400 } && { count _e4 == 8 }] call ASET_fnc_check;
_st4 set ["activeResponses", []];
{ _y set ["cooldowns", createHashMap] } forEach _regs4;

// the 60 s tick drives budgets only while the flag is on
_regB set ["budget", [0, 0]];
_st4 set ["lastTick", serverTime - 60];
call A3U_ASE_fnc_tick;
private _lt = (_regB get "budget") select 0;
_regB set ["budget", [0, 0]];
A3U_ASE_budgets = false;
_st4 set ["lastTick", serverTime - 60];
call A3U_ASE_fnc_tick;
private _ltOff = (_regB get "budget") select 0;
A3U_ASE_budgets = true;
format ["tick accrue on %1 off %2", _lt, _ltOff] call ASET_fnc_log;
["T330 tick accrues budgets; frozen with the flag off", _lt > 0 && { _ltOff == 0 }] call ASET_fnc_check;

// persistence: ledgers and wStart survive; a loaded ledger is not cut at init
_regB set ["budget", [1e5, 7]];
private _wS = +(_st4 get "wStart");
private _sd8 = createHashMap; [_sd8] call A3U_ASE_fnc_onGameSave;
call ASET_fnc_reset;
[_sd8] call A3U_ASE_fnc_onGameLoad;
call A3U_ASE_fnc_init;
private _rl8 = (A3U_ASE_state get "regions") get _rB;
["T340 ledger and wStart survive save/load (not clamped at init)", (_rl8 get "budget") isEqualTo [1e5, 7] && { (A3U_ASE_state get "wStart") isEqualTo _wS } && { ((_rl8 get "budgetCap") select 0) > 0 }] call ASET_fnc_check;

// restore
{ _x params ["_n", "_v"]; missionNamespace setVariable [_n, [_v, nil] select (_v isEqualTo "ASET_nil")] } forEach _saved4;
A3U_ASE_ladder = true;
A3U_ASE_heat = true;

// ===================================================================== Phase 5: stealth, bodies, town gunfire, police sweeps
A3U_ASE_ladder = false; A3U_ASE_heat = false; A3U_ASE_budgets = false;
A3U_ASE_stealth = true; A3U_ASE_police = true;
A3U_ASE_suppressedAudible = 0.3; A3U_ASE_noticeRadius = 35; A3U_ASE_bodySpotRadius = 120; A3U_ASE_bodyTimeout = 30;
A3U_ASE_townGunfireCooldown = 60; A3U_ASE_evidenceThreshold = 3;
private _st5 = A3U_ASE_state;
_st5 set ["incidents", []]; _st5 set ["bodies", []]; _st5 set ["activeResponses", []];
private _saved5 = ["A3A_hasACE", "A3A_resourcesDefenceOcc", "A3A_GCThreshold"] apply { [_x, missionNamespace getVariable [_x, "ASET_nil"]] };
if (isNil "A3A_hasACE") then { A3A_hasACE = false };
A3A_resourcesDefenceOcc = 0;
if (isNil "A3A_GCThreshold") then { A3A_GCThreshold = 20 };   // read by the upstream kill handler (despawn queue)
private _last5 = { private _l = A3U_ASE_state get "incidents"; _l param [count _l - 1, []] };
private _fnc_mk = {
    params ["_side", "_cls", "_pos"];
    private _u = (createGroup [_side, true]) createUnit [_cls, _pos, [], 0, "CAN_COLLIDE"];
    _u disableAI "ALL";
    _u setPosATL _pos;
    _u
};
private _spawned5 = [];

["T400 stealth functions and settings", !isNil "A3U_ASE_fnc_isQuietKill" && { !isNil "A3U_ASE_fnc_bodyScan" } && { (missionNamespace getVariable ["A3U_ASE_noticeRadius", -1]) == 35 }] call ASET_fnc_check;

// open, flat land (4000,4000 is sea on Altis: bodies sink and sight checks fail)
private _p5 = [markerPos (outposts select 0), 400, 2500, 80, 0, 0.1, 0] call BIS_fnc_findSafePos;
_p5 = [_p5 select 0, _p5 select 1, 0];
format ["phase 5 test position %1 surfaceIsWater %2", _p5, surfaceIsWater _p5] call ASET_fnc_log;
private _killer = [teamPlayer, "I_G_Soldier_F", _p5] call _fnc_mk;
removeAllWeapons _killer;
_killer addMagazine "30Rnd_65x39_caseless_mag";
_killer addWeapon "arifle_MX_F";
_killer addPrimaryWeaponItem "muzzle_snds_H";
_killer selectWeapon "arifle_MX_F";
private _vic = [Occupants, "B_Soldier_F", _p5 vectorAdd [60, 0, 0]] call _fnc_mk;
_spawned5 append [_killer, _vic];
format ["killer weapon %1 items %2 audible %3", currentWeapon _killer, _killer weaponAccessories currentWeapon _killer,
    getNumber (configFile >> "CfgWeapons" >> "muzzle_snds_H" >> "ItemInfo" >> "AmmoCoef" >> "audibleFire")] call ASET_fnc_log;
["T401 suppressed kill, no witness -> quiet", [_vic, _killer] call A3U_ASE_fnc_isQuietKill] call ASET_fnc_check;
private _wit = [Occupants, "B_Soldier_F", _p5 vectorAdd [66, 0, 0]] call _fnc_mk;
["T402 a witness within the notice radius -> not quiet", !([_vic, _killer] call A3U_ASE_fnc_isQuietKill)] call ASET_fnc_check;
deleteVehicle _wit;
_killer removePrimaryWeaponItem "muzzle_snds_H";
["T403 unsuppressed weapon -> not quiet", !([_vic, _killer] call A3U_ASE_fnc_isQuietKill)] call ASET_fnc_check;
_killer addPrimaryWeaponItem "muzzle_snds_H";
private _unarmed = [Occupants, "B_Soldier_F", _p5 vectorAdd [0, 60, 0]] call _fnc_mk;
removeAllWeapons _unarmed;
_spawned5 pushBack _unarmed;
["T404 unarmed (surrendered) victim -> never quiet", !([_unarmed, _killer] call A3U_ASE_fnc_isQuietKill)] call ASET_fnc_check;
["T405 non-rebel killer -> not quiet", !([_vic, _unarmed] call A3U_ASE_fnc_isQuietKill)] call ASET_fnc_check;

// onEntityKilled defers infantry kills while stealth is on; a tagged (quiet) body raises nothing there
private _v2 = [Occupants, "B_Soldier_F", _p5 vectorAdd [-60, 0, 0]] call _fnc_mk;
private _v3 = [Occupants, "B_Soldier_F", _p5 vectorAdd [-60, 30, 0]] call _fnc_mk;
_spawned5 append [_v2, _v3];
_st5 set ["incidents", []];
_v2 setVariable ["A3U_ASE_quiet", true];
[_v2, _killer, _killer] call A3U_ASE_fnc_onEntityKilled;
[_v3, _killer, _killer] call A3U_ASE_fnc_onEntityKilled;
private _nNow = count (_st5 get "incidents");
sleep 3;
private _types5 = (_st5 get "incidents") apply { _x select 1 };
format ["deferred kills: immediately %1 after 3 s %2", _nNow, _types5] call ASET_fnc_log;
["T410 stealth on: infantry kill judged after the defer, quiet body ignored", _nNow == 0 && { _types5 isEqualTo ["KILL_INF"] }] call ASET_fnc_check;
A3U_ASE_stealth = false;
_st5 set ["incidents", []];
[_v3, _killer, _killer] call A3U_ASE_fnc_onEntityKilled;
["T411 stealth off: no defer (Phase 2 behaviour)", ((call _last5) param [1, ""]) == "KILL_INF"] call ASET_fnc_check;
A3U_ASE_stealth = true;

// the upstream fn_enemyUnitKilledEH hook, quiet path (the loud path would start AIreactOnKill)
_st5 set ["incidents", []]; _st5 set ["bodies", []];
private _v4 = [Occupants, "B_Soldier_F", _p5 vectorAdd [0, -60, 0]] call _fnc_mk;
_spawned5 pushBack _v4;
_v4 setDamage 1;
[_v4, _killer] call A3A_fnc_enemyUnitKilledEH;
sleep 0.5;
format ["enemyUnitKilledEH hook: bodies %1 incidents %2 tag %3", count (_st5 get "bodies"), (_st5 get "incidents") apply { _x select 1 }, _v4 getVariable ["A3U_ASE_quiet", false]] call ASET_fnc_log;
["T420 upstream kill handler: quiet kill -> tracked body + QUIET_KILL, body tagged", count (_st5 get "bodies") == 1 && { ((call _last5) param [1, ""]) == "QUIET_KILL" } && { _v4 getVariable ["A3U_ASE_quiet", false] }] call ASET_fnc_check;
A3U_ASE_enabled = false;
_st5 set ["bodies", []];
private _v5 = [Occupants, "B_Soldier_F", _p5 vectorAdd [0, -90, 0]] call _fnc_mk;
_spawned5 pushBack _v5;
_v5 setDamage 1;
private _aseQuietOff = (missionNamespace getVariable ["A3U_ASE_enabled", false]) && { missionNamespace getVariable ["A3U_ASE_stealth", false] } && { [_v5, _killer] call A3U_ASE_fnc_isQuietKill };
A3U_ASE_enabled = true;
["T421 hook condition is false with the master switch off", !_aseQuietOff] call ASET_fnc_check;

// body scan
{ if (_x != _killer) then { deleteVehicle _x } } forEach _spawned5;   // no other living soldier may see the test body
_spawned5 = [_killer];
_st5 set ["bodies", []]; _st5 set ["incidents", []];
private _b1 = [Occupants, "B_Soldier_F", _p5 vectorAdd [30, 30, 0]] call _fnc_mk;
_spawned5 pushBack _b1;
_b1 setDamage 1;
[_b1, _killer, Occupants] call A3U_ASE_fnc_onQuietKill;
[true] call A3U_ASE_fnc_bodyScan;
["T430 no enemy in sight -> body stays hidden", count (_st5 get "bodies") == 1] call ASET_fnc_check;
private _found0 = _st5 get "bodiesFound";
private _finder = [Occupants, "B_Soldier_F", _p5 vectorAdd [30, 42, 0]] call _fnc_mk;
_spawned5 pushBack _finder;
[true] call A3U_ASE_fnc_bodyScan;
format ["after finder: bodies %1 found %2 -> %3 incidents %4", count (_st5 get "bodies"), _found0, _st5 get "bodiesFound", (_st5 get "incidents") apply { _x select 1 }] call ASET_fnc_log;
["T431 enemy in sight -> BODY_FOUND, body resolved", (_st5 get "bodies") isEqualTo [] && { (_st5 get "bodiesFound") == _found0 + 1 } && { ((call _last5) param [1, ""]) == "BODY_FOUND" }] call ASET_fnc_check;
private _lost0 = _st5 get "bodiesLost";
private _b2 = "Land_Can_V3_F" createVehicle (_p5 vectorAdd [1500, 0, 0]);
[_b2, _killer, Occupants] call A3U_ASE_fnc_onQuietKill;
((_st5 get "bodies") select 0) set [3, serverTime - 4000];
private _b3 = "Land_Can_V3_F" createVehicle (_p5 vectorAdd [1600, 0, 0]);
[_b3, _killer, Occupants] call A3U_ASE_fnc_onQuietKill;
deleteVehicle _b3;
sleep 0.5;   // deletion lands on the next frame
[true] call A3U_ASE_fnc_bodyScan;
["T432 timed-out and deleted bodies -> never found", (_st5 get "bodies") isEqualTo [] && { (_st5 get "bodiesLost") == _lost0 + 2 }] call ASET_fnc_check;
deleteVehicle _b2;
private _cans = [];
for "_i" from 1 to 42 do {
    private _c = "Land_Can_V3_F" createVehicle (_p5 vectorAdd [2000 + _i, 0, 0]);
    _cans pushBack _c;
    [_c, _killer, Occupants] call A3U_ASE_fnc_onQuietKill;
};
["T433 tracked bodies capped at 40", count (_st5 get "bodies") == 40] call ASET_fnc_check;
_st5 set ["bodies", []];
{ deleteVehicle _x } forEach _cans;

// town gunfire
if (_townOcc isNotEqualTo []) then {
    private _tpos = markerPos (_townOcc select 0);
    _st5 set ["incidents", []];
    (_st5 get "townGunfire") deleteAt (_townOcc select 0);
    [_tpos, _killer] call A3U_ASE_fnc_onCivFiredNear;
    private _n1 = count (_st5 get "incidents");
    [_tpos, _killer] call A3U_ASE_fnc_onCivFiredNear;
    private _n2 = count (_st5 get "incidents");
    (_st5 get "townGunfire") deleteAt (_townOcc select 0);
    [_tpos, _finder] call A3U_ASE_fnc_onCivFiredNear;
    private _n3 = count (_st5 get "incidents");
    A3U_ASE_police = false;
    [_tpos, _killer] call A3U_ASE_fnc_onCivFiredNear;
    private _n4 = count (_st5 get "incidents");
    A3U_ASE_police = true;
    ["T440 rebel fire near a civilian in an enemy town -> GUNFIRE_TOWN", _n1 == 1 && { ((call _last5) param [1, ""]) == "GUNFIRE_TOWN" }] call ASET_fnc_check;
    ["T441 throttled per town; enemy firer and police flag off ignored", _n2 == 1 && { _n3 == 1 } && { _n4 == 1 }] call ASET_fnc_check;
} else { "T440/T441 skipped: no Occupant town" call ASET_fnc_log };

// police sweep judgement (escalation refused: the defence pool is 0 here, so nothing is spawned)
A3U_ASE_heat = true;
private _pq = [6000, 6000, 0];
private _rq = [_pq] call A3U_ASE_fnc_regionOf;
_st5 set ["incidents", []];
["heat", _rq, 20] call A3U_ASE_fnc_debugSet;
private _e1 = ["ASETESTPOL1", Occupants, _pq, false, false, false] call A3U_ASE_fnc_policeEvaluate;
private _e2 = ["ASETESTPOL1", Occupants, _pq, false, false, true] call A3U_ASE_fnc_policeEvaluate;
private _h2 = ((_st5 get "regions") get _rq) get "heat";
private _e3 = ["ASETESTPOL1", Occupants, _pq, true, false, false] call A3U_ASE_fnc_policeEvaluate;
format ["sweep: %1 %2 heat %3 %4", _e1, _e2, _h2, _e3] call ASET_fnc_log;
["T450 sweep: nothing yet -> continue; final with nothing -> quiet, HEAT -5; then closed", _e1 == "continue" && { _e2 == "quiet" } && { abs (_h2 - 15) < 0.01 } && { _e3 == "closed" }] call ASET_fnc_check;
private _e4 = ["ASETESTPOL2", Occupants, _pq, true, false, false] call A3U_ASE_fnc_policeEvaluate;
private _h4 = ((_st5 get "regions") get _rq) get "heat";
private _e5 = ["ASETESTPOL3", Occupants, _pq, false, true, false] call A3U_ASE_fnc_policeEvaluate;
["T451 rebels found or police lost -> escalated, HEAT +5", _e4 == "escalated" && { abs (_h4 - 20) < 0.01 } && { _e5 == "escalated" }] call ASET_fnc_check;
_st5 set ["incidents", []];
private _e6 = ["ASETESTPOL4", Occupants, _pq, false, false, false] call A3U_ASE_fnc_policeEvaluate;
["BODY_FOUND", _pq vectorAdd [50, 0, 0], Occupants, 1, "test", false] call A3U_ASE_fnc_reportIncident;
["GUNFIRE_TOWN", _pq vectorAdd [0, 50, 0], Occupants, 1, "test", false] call A3U_ASE_fnc_reportIncident;
private _e7 = ["ASETESTPOL4", Occupants, _pq, false, false, false] call A3U_ASE_fnc_policeEvaluate;
["T452 evidence (body found 2 + incident 1 >= 3) -> escalated", _e6 == "continue" && { _e7 == "escalated" }] call ASET_fnc_check;
["T453 escalation respects the defence pool (0 here) -> refused", (["ASETESTPOL5", Occupants, _pq] call A3U_ASE_fnc_policeEscalate) == 0 && { (_st5 get "activeResponses") isEqualTo [] }] call ASET_fnc_check;
["heat", _rq, 0] call A3U_ASE_fnc_debugSet;

// cleanup
{ deleteVehicle _x } forEach _spawned5;
{ _x params ["_n", "_v"]; missionNamespace setVariable [_n, [_v, nil] select (_v isEqualTo "ASET_nil")] } forEach _saved5;
_st5 set ["bodies", []]; _st5 set ["incidents", []];
A3U_ASE_ladder = true; A3U_ASE_heat = true; A3U_ASE_budgets = true;

// ===================================================================== Phase 6: domains, doctrine, explosive detection
A3U_ASE_ladder = false; A3U_ASE_heat = false; A3U_ASE_budgets = false; A3U_ASE_stealth = false;
A3U_ASE_domains = true;
A3U_ASE_domainGain = 1; A3U_ASE_domainHalfLife = 90; A3U_ASE_doctrineHyst = 10; A3U_ASE_doctrineMinDwell = 10;
private _st6 = A3U_ASE_state;
private _regs6 = _st6 get "regions";
{ _y set ["domains", [0, 0, 0, 0, 0]]; _y set ["doctrine", [0, 0, 0, 0, 0]]; _y set ["doctrineSince", [-1e6, -1e6, -1e6, -1e6, -1e6]] } forEach _regs6;
_st6 set ["globalDoctrine", [0, 0, 0, 0, 0]];
_st6 set ["incidents", []]; _st6 set ["activeResponses", []];
_st6 set ["doctrineCd", createHashMap];
call A3U_ASE_fnc_doctrinePublish;
private _savedPool6 = missionNamespace getVariable ["A3A_resourcesDefenceOcc", "ASET_nil"];
A3A_resourcesDefenceOcc = 100000;
private _last6 = { private _l = A3U_ASE_state get "incidents"; _l param [count _l - 1, []] };

["T500 doctrine functions and settings", !isNil "A3U_ASE_fnc_domainTick" && { !isNil "A3U_ASE_fnc_onLocationSpawn" } && { (missionNamespace getVariable ["A3U_ASE_domainHalfLife", -1]) == 90 }] call ASET_fnc_check;

// feeding
private _op6 = (outposts select { sidesX getVariable [_x, sideUnknown] == Occupants }) select 0;
private _r6 = [_op6] call A3U_ASE_fnc_regionOf;
private _reg6 = _regs6 get _r6;
private _p6 = markerPos _op6;
// keep the incident-driven effects quiet (they would call supports at the setup screen)
{ (_st6 get "doctrineCd") set [_x, 1e9] } forEach ["indirect:" + _r6, "sniper:" + _r6, "recon:occ", "sead:occ"];
["AMBUSH", _p6, Occupants, 1, "test", false] call A3U_ASE_fnc_reportIncident;
["KILL_POLICE", _p6, Occupants, 1, "test", false] call A3U_ASE_fnc_reportIncident;
private _fac = (factories + resourcesX) select 0;
["INFRA_LOST", _p6, Occupants, 1, _fac, false] call A3U_ASE_fnc_reportIncident;
["INFRA_LOST", _p6, Occupants, 1, _op6, false] call A3U_ASE_fnc_reportIncident;
format ["domains after feed: %1", _reg6 get "domains"] call ASET_fnc_log;
["T501 incidents feed their domains (AMBUSH asym 8, KILL_POLICE coin 4, factory -> logistics 10, outpost -> base 10)", (_reg6 get "domains") isEqualTo [0, 10, 10, 4, 8]] call ASET_fnc_check;
A3U_ASE_domainGain = 2;
["KILL_AIR", _p6, Occupants, 1, "test", false] call A3U_ASE_fnc_reportIncident;
A3U_ASE_domainGain = 1;
["T502 domain gain", ((_reg6 get "domains") select 0) == 16] call ASET_fnc_check;

private _lvs = [[24, 0], [25, 0], [80, 0], [70, 3], [60, 3], [42, 2], [36, 2]] apply { _x call A3U_ASE_fnc_doctrineLevelOf };
format ["levels: %1", _lvs] call ASET_fnc_log;
["T503 levels 25/50/75 with hysteresis 10", _lvs isEqualTo [0, 1, 3, 3, 2, 2, 1]] call ASET_fnc_check;

// tick: decay, level change, event, publish, dwell
ASET_doc = [];
private _ehD = ["A3U_ASE_doctrine", { ASET_doc pushBack _this }] call CBA_fnc_addEventHandler;
_reg6 set ["domains", [0, 0, 0, 0, 60]];
[60] call A3U_ASE_fnc_domainTick;
private _asym = (_reg6 get "domains") select 4;
format ["tick: asym %1 doctrine %2 events %3", _asym, _reg6 get "doctrine", ASET_doc] call ASET_fnc_log;
["T504 tick decays scores (90 min half-life) and sets the level", abs (_asym - 60 * 0.5 ^ (60 / 5400)) < 0.001 && { ((_reg6 get "doctrine") select 4) == 2 }] call ASET_fnc_check;
["T505 doctrine change raises the doctrine event", (ASET_doc findIf { _x isEqualTo [_r6, 4, 0, 2] }) != -1] call ASET_fnc_check;
["T506 published for the region's markers (any machine reads it)", ([_op6] call A3U_ASE_fnc_doctrineAt) isEqualTo [0, 0, 0, 0, 2]] call ASET_fnc_check;
_reg6 set ["domains", [0, 0, 0, 0, 90]];
[60] call A3U_ASE_fnc_domainTick;
private _lvDwell = ((_reg6 get "doctrine") select 4);
(_reg6 get "doctrineSince") set [4, -1e6];
[60] call A3U_ASE_fnc_domainTick;
["T507 minimum dwell holds a level, then it moves", _lvDwell == 2 && { ((_reg6 get "doctrine") select 4) == 3 }] call ASET_fnc_check;
["A3U_ASE_doctrine", _ehD] call CBA_fnc_removeEventHandler;
private _g = (_st6 get "globalDomains") select 4;
private _col = (values _regs6) apply { (_x get "domains") select 4 }; _col sort false;
["T508 global score = mean of the top three regions", abs (_g - ((_col select [0, 3]) call BIS_fnc_arithmeticMean)) < 0.001] call ASET_fnc_check;

// COIN L2 (police at any town incident) and L3 (checkpoint strictness)
if (_townOcc isNotEqualTo []) then {
    private _tp = markerPos (_townOcc select 0);
    private _tr = [_tp] call A3U_ASE_fnc_regionOf;
    private _treg = _regs6 get _tr;
    _st6 set ["incidents", []];
    { _y set ["cooldowns", createHashMap] } forEach _regs6;
    private _trec = [serverTime, "GUNFIRE_TOWN", _tp, Occupants, 0.2, 0.5, _tr, "test"];
    (_st6 get "incidents") pushBack _trec;
    private _q0 = [_trec] call A3U_ASE_fnc_planResponse;
    _treg set ["doctrine", [0, 0, 0, 2, 0]];
    private _q1 = [_trec] call A3U_ASE_fnc_planResponse;
    format ["COIN L2: %1 -> %2", _q0, _q1] call ASET_fnc_log;
    ["T510 COIN L2: a minor town incident gets police", (_q0 select 0) == 0 && { (_q1 select 0) == 1 }] call ASET_fnc_check;
    _treg set ["doctrine", [0, 0, 0, 3, 0]];
    call A3U_ASE_fnc_doctrinePublish;
    private _lock = missionNamespace getVariable ["A3U_ASE_lockdownMarkers", []];
    ["T511 COIN L3: checkpoint strictness for the region (HEAT off)", ((_treg get "markers") - _lock) isEqualTo []] call ASET_fnc_check;
    _treg set ["doctrine", [0, 0, 0, 0, 0]];
    call A3U_ASE_fnc_doctrinePublish;
    ["T512 strictness withdrawn with the level", ((_treg get "markers") arrayIntersect (missionNamespace getVariable ["A3U_ASE_lockdownMarkers", []])) isEqualTo []] call ASET_fnc_check;
} else { "T510-T512 skipped: no Occupant town" call ASET_fnc_log };

// Asym L3: ambush pushes killZones
if (isNil "killZones") then { "T513 skipped: killZones not created at the setup screen" call ASET_fnc_log } else {
    _reg6 set ["doctrine", [0, 0, 0, 0, 3]];
    private _bases = (airportsX + milbases + outposts) select { sidesX getVariable [_x, sideUnknown] == Occupants && { markerPos _x distance2D _p6 < 5000 } };
    private _before = _bases apply { count (killZones getVariable [_x, []]) };
    ["AMBUSH", _p6, Occupants, 1, "test", false] call A3U_ASE_fnc_reportIncident;
    private _after = _bases apply { count (killZones getVariable [_x, []]) };
    format ["killZones: %1 bases, before %2 after %3", count _bases, _before, _after] call ASET_fnc_log;
    ["T513 Asym L3: an ambush is added to the killZones of nearby bases", _bases isNotEqualTo [] && { (_after findIf { true }) != -1 } && { _after isEqualTo (_before apply { _x + 1 }) }] call ASET_fnc_check;
    { killZones setVariable [_x, [], true] } forEach _bases;
};

// cooldown bookkeeping of the incident-driven effects (reveal path; no rebels there so nothing to send)
_reg6 set ["doctrine", [2, 0, 0, 0, 0]];
(_st6 get "doctrineCd") deleteAt "recon:occ";
["KILL_AIR", _p6, Occupants, 1, "test", false, _p6 vectorAdd [300, 0, 0]] call A3U_ASE_fnc_reportIncident;
["T514 Air L2 fires on an aircraft loss with a known origin (cooldown armed)", ((_st6 get "doctrineCd") getOrDefault ["recon:occ", 0]) > serverTime && { (((call _last6) select 8) distance2D (_p6 vectorAdd [300, 0, 0])) < 1 }] call ASET_fnc_check;
_reg6 set ["doctrine", [0, 0, 0, 0, 0]];

// explosive detection and doctrine detachments in the kill pass
private _grpR6 = createGroup [teamPlayer, true];
private _reb6 = _grpR6 createUnit ["I_G_Soldier_F", _p6 vectorAdd [400, 0, 0], [], 0, "NONE"];
private _veh6 = createVehicle ["B_MRAP_01_F", _p6 vectorAdd [300, 300, 0], [], 0, "NONE"];
_veh6 setVariable ["ownerSide", Occupants];
[_veh6] call A3U_ASE_fnc_watchExplosive;
["T520 explosive watch installed on a local vehicle", _veh6 getVariable ["A3U_ASE_watchExplosive", false]] call ASET_fnc_check;
_st6 set ["incidents", []];
_veh6 setVariable ["A3U_ASE_explosive", true];
[_veh6, _reb6, _reb6] call A3U_ASE_fnc_onEntityKilled;
["T521 mined vehicle -> EXPLOSIVE", ((call _last6) param [1, ""]) == "EXPLOSIVE"] call ASET_fnc_check;
_st6 set ["incidents", []];
_veh6 setVariable ["A3U_ASE_convoy", true];
[_veh6, _reb6, _reb6] call A3U_ASE_fnc_onEntityKilled;
private _t6 = (_st6 get "incidents") apply { _x select 1 };
["T522 mined convoy vehicle -> CONVOY_HIT and EXPLOSIVE", ("CONVOY_HIT" in _t6) && { "EXPLOSIVE" in _t6 }] call ASET_fnc_check;
private _grpO6 = createGroup [Occupants, true];
private _det = _grpO6 createUnit ["B_Soldier_F", _p6, [], 0, "CAN_COLLIDE"];
_det setPosATL _p6;
_det setVariable ["A3U_ASE_extraMarker", _op6];
(_st6 get "baseHits") deleteAt _op6;
[_det, _reb6, _reb6] call A3U_ASE_fnc_onEntityKilled;
["T523 a detachment soldier killed at its base counts as base assault, not transit", _op6 in (_st6 get "baseHits")] call ASET_fnc_check;
{ deleteVehicle _x } forEach [_reb6, _veh6, _det];

// doctrine detachments at a spawning location
if (isNil "A3A_faction_occ") then { "T530 skipped: factions not loaded at the setup screen" call ASET_fnc_log } else {
    _reg6 set ["doctrine", [0, 0, 3, 0, 0]];
    call A3U_ASE_fnc_doctrinePublish;
    [_op6, "Outpost", true] call A3U_ASE_fnc_onLocationSpawn;
    sleep 4;
    private _eg = (missionNamespace getVariable ["A3U_ASE_extraGroups", createHashMap]) getOrDefault [_op6, []];
    private _egUnits = 0; { _egUnits = _egUnits + count units _x } forEach _eg;
    format ["detachments at %1: %2 groups %3 units, tagged %4", _op6, count _eg, _egUnits, (_eg findIf { (units _x findIf { (_x getVariable ["A3U_ASE_extraMarker", ""]) != _op6 }) != -1 }) == -1] call ASET_fnc_log;
    ["T530 Base L3: three detachments spawn with the location (military, elite, special forces)", count _eg == 3 && { _egUnits > 0 }] call ASET_fnc_check;
    [_op6, "Outpost", false] call A3U_ASE_fnc_onLocationSpawn;
    sleep 0.5;
    ["T531 detachments removed when the location despawns", (_eg findIf { !isNull _x && { (units _x) isNotEqualTo [] } }) == -1 && { !(_op6 in A3U_ASE_extraGroups) }] call ASET_fnc_check;
    _reg6 set ["doctrine", [0, 0, 0, 0, 0]];
    call A3U_ASE_fnc_doctrinePublish;
    [_op6, "Outpost", true] call A3U_ASE_fnc_onLocationSpawn;
    sleep 1;
    ["T532 no doctrine -> no detachment", !(_op6 in A3U_ASE_extraGroups)] call ASET_fnc_check;
    [_op6, "Outpost", false] call A3U_ASE_fnc_onLocationSpawn;
};

// persistence and the flag off
_reg6 set ["doctrine", [1, 0, 2, 0, 3]];
_reg6 set ["domains", [30, 0, 55, 0, 80]];
private _sd9 = createHashMap; [_sd9] call A3U_ASE_fnc_onGameSave;
call ASET_fnc_reset;
missionNamespace setVariable ["A3U_ASE_doctrinePub", nil, true]; A3U_ASE_doctrineSent = nil;
[_sd9] call A3U_ASE_fnc_onGameLoad;
call A3U_ASE_fnc_init;
["T540 doctrine survives save/load and is republished at init", (((A3U_ASE_state get "regions") get _r6) get "doctrine") isEqualTo [1, 0, 2, 0, 3] && { ([_op6] call A3U_ASE_fnc_doctrineAt) isEqualTo [1, 0, 2, 0, 3] }] call ASET_fnc_check;
A3U_ASE_domains = false;
private _reg9 = (A3U_ASE_state get "regions") get _r6;
private _dBefore = +(_reg9 get "domains");
["AMBUSH", _p6, Occupants, 1, "test", false] call A3U_ASE_fnc_reportIncident;
[60] call A3U_ASE_fnc_domainTick;
call A3U_ASE_fnc_doctrinePublish;
["T541 domains off: no feeding, no decay, nothing published, doctrineAt zero", (_reg9 get "domains") isEqualTo _dBefore && { ([_op6] call A3U_ASE_fnc_doctrineAt) isEqualTo [0, 0, 0, 0, 0] } && { count (missionNamespace getVariable ["A3U_ASE_doctrinePub", createHashMap]) == 0 }] call ASET_fnc_check;

// restore
A3A_resourcesDefenceOcc = [_savedPool6, nil] select (_savedPool6 isEqualTo "ASET_nil");
A3U_ASE_domains = true;
{ _y set ["domains", [0, 0, 0, 0, 0]]; _y set ["doctrine", [0, 0, 0, 0, 0]] } forEach (A3U_ASE_state get "regions");
missionNamespace setVariable ["A3U_ASE_doctrinePub", nil, true]; A3U_ASE_doctrineSent = nil;
missionNamespace setVariable ["A3U_ASE_lockdownMarkers", nil, true]; A3U_ASE_lockdownSent = nil;
A3U_ASE_ladder = true; A3U_ASE_heat = true; A3U_ASE_budgets = true; A3U_ASE_stealth = true;

// ===================================================================== Phase 7: FPS tiers, patrol scaling, auto-QRF
A3U_ASE_ladder = false; A3U_ASE_heat = false; A3U_ASE_budgets = false; A3U_ASE_stealth = false; A3U_ASE_domains = false;
A3U_ASE_perfPatrols = false;     // the live 5 s sampler idles; the tests drive perfUpdate directly
A3U_ASE_fpsReduced = 35; A3U_ASE_fpsDynamic = 25; A3U_ASE_fpsHyst = 3; A3U_ASE_maxAmbientPatrols = 8;
private _st7 = A3U_ASE_state;

["T600 perf functions and settings", !isNil "A3U_ASE_fnc_perfUpdate" && { !isNil "A3U_ASE_fnc_baseCritCheck" } && { (missionNamespace getVariable ["A3U_ASE_baseCritLoss", -1]) == 0.4 }] call ASET_fnc_check;

private _tiers = [[40, 0], [31, 0], [33, 0], [37, 1], [39, 1], [21, 1], [23, 1], [27, 2], [29, 2], [10, 0]] apply { _x call A3U_ASE_fnc_perfTierOf };
format ["perf tiers: %1", _tiers] call ASET_fnc_log;
["T601 tiers 35 / 25 with hysteresis 3", _tiers isEqualTo [0, 1, 0, 1, 0, 2, 1, 2, 1, 2]] call ASET_fnc_check;

_st7 set ["fps", [60, createHashMap, 0, -1e6, 60]];
A3U_ASE_patrolMulSent = nil; A3U_ASE_patrolMul = nil;
ASET_perf = [];
private _ehP = ["A3U_ASE_perfTier", { ASET_perf pushBack _this }] call CBA_fnc_addEventHandler;
[20] call A3U_ASE_fnc_perfUpdate;
["T602 low FPS -> DYNAMIC, multiplier 0.3 published, event", ((_st7 get "fps") select 2) == 2 && { (missionNamespace getVariable ["A3U_ASE_patrolMul", -1]) == 0.3 } && { (ASET_perf select 0) select [0, 2] isEqualTo [0, 2] }] call ASET_fnc_check;
[60] call A3U_ASE_fnc_perfUpdate;
private _held = ((_st7 get "fps") select 2);
(_st7 get "fps") set [3, -1e6];
[60] call A3U_ASE_fnc_perfUpdate;
["T603 a tier holds 60 s, then recovers to FULL (multiplier 1)", _held == 2 && { ((_st7 get "fps") select 2) == 0 } && { (missionNamespace getVariable ["A3U_ASE_patrolMul", -1]) == 1 }] call ASET_fnc_check;
["A3U_ASE_perfTier", _ehP] call CBA_fnc_removeEventHandler;

[30, 99] call A3U_ASE_fnc_fpsReport;
(_st7 get "fps") set [3, -1e6];
[60] call A3U_ASE_fnc_perfUpdate;
["T604 the worst headless client sets the effective FPS (30 -> REDUCED)", ((_st7 get "fps") select 4) == 30 && { ((_st7 get "fps") select 2) == 1 } && { A3U_ASE_patrolMul == 0.6 }] call ASET_fnc_check;
(((_st7 get "fps") select 1) get 99) set [1, serverTime - 61];
(_st7 get "fps") set [3, -1e6];
[60] call A3U_ASE_fnc_perfUpdate;
["T605 a report older than 60 s is dropped", !(99 in ((_st7 get "fps") select 1)) && { ((_st7 get "fps") select 2) == 0 }] call ASET_fnc_check;

A3U_ASE_perfPatrols = true;
A3U_ASE_patrolMul = 0.3;
private _sc = [[4], [10], [0], [1]] apply { _x call A3U_ASE_fnc_patrolScale };
A3U_ASE_patrolMul = 1;
private _sc2 = [[12, true], [12, false]] apply { _x call A3U_ASE_fnc_patrolScale };
A3U_ASE_perfPatrols = false;
A3U_ASE_patrolMul = 0.3;
private _sc3 = [[4], [12, true]] apply { _x call A3U_ASE_fnc_patrolScale };
A3U_ASE_patrolMul = 1; A3U_ASE_patrolMulSent = 1;
format ["patrol scale: %1 %2 %3", _sc, _sc2, _sc3] call ASET_fnc_log;
["T606 patrol scaling (x0.3, at least 1, hard cap 8 for road patrols)", _sc isEqualTo [1, 3, 0, 1] && { _sc2 isEqualTo [8, 12] }] call ASET_fnc_check;
["T607 perfPatrols off: counts unchanged", _sc3 isEqualTo [4, 12]] call ASET_fnc_check;

// auto-QRF decisions
A3U_ASE_autoQRF = true;
A3U_ASE_baseQRFCooldown = 15; A3U_ASE_baseCritLoss = 0.4; A3U_ASE_baseCritDamage = 60;
private _op7 = (outposts select { sidesX getVariable [_x, sideUnknown] == Occupants }) select 0;
private _p7 = markerPos _op7;
private _spBefore = spawner getVariable [_op7, 2];
private _garBefore = +(garrison getVariable [_op7, []]);
private _lastCrit = { (A3U_ASE_state getOrDefault ["lastCrit", ["", ""]]) select 1 };
_st7 set ["baseQRF", createHashMap];

[_p7, Occupants, _op7, []] call A3U_ASE_fnc_baseCritCheck;
["T610 a despawned base never calls", (call _lastCrit) == "not spawned"] call ASET_fnc_check;
spawner setVariable [_op7, 0];
// createSupport needs a running campaign: an active TROOPS strike makes every critical check stop
// at the dedupe step, just before it (the "sent" path is in the in-game checklist)
private _ssNil = isNil "A3A_supportStrikes"; if (_ssNil) then { A3A_supportStrikes = [] };
private _strike7 = [Occupants, "TROOPS", _p7, time + 3600, 3600, 100];
A3A_supportStrikes pushBack _strike7;
private _full7 = [_op7, true] call A3A_fnc_garrisonSize;
garrison setVariable [_op7, []];
[_p7 vectorAdd [50, 0, 0], Occupants, "", []] call A3U_ASE_fnc_baseCritCheck;
private _r7 = (_st7 get "regions") get ([_op7] call A3U_ASE_fnc_regionOf);
format ["auto-QRF: full garrison %1 -> %2, baseDamage %3", _full7, call _lastCrit, (_r7 get "baseDamage") getOrDefault [_op7, []]] call ASET_fnc_log;
["T611 empty garrison: the nearest site is critical (lossFrac 1 saved in baseDamage)", (call _lastCrit) == "dedupe" && { (((_r7 get "baseDamage") getOrDefault [_op7, [0]]) select 0) == 1 }] call ASET_fnc_check;
["T614 an active TROOPS strike nearby -> no second QRF", ((A3U_ASE_state get "lastCrit") select 0) == _op7] call ASET_fnc_check;
garrison setVariable [_op7, _garBefore];
private _fullList = []; _fullList resize [_full7 max 1, "B_Soldier_F"];
garrison setVariable [_op7, _fullList];
[_p7, Occupants, _op7, []] call A3U_ASE_fnc_baseCritCheck;
["T612 a full garrison without recent damage is not critical", (call _lastCrit) == "not critical"] call ASET_fnc_check;
garrison setVariable [_op7, []];
(_st7 get "baseQRF") set [_op7, serverTime + 600];
[_p7, Occupants, _op7, []] call A3U_ASE_fnc_baseCritCheck;
["T613 per-site cooldown", (call _lastCrit) == "cooldown"] call ASET_fnc_check;
(_st7 get "baseQRF") deleteAt _op7;
A3A_supportStrikes = A3A_supportStrikes - [_strike7];
A3U_ASE_budgets = true;
{ _y set ["budget", [0, 0]] } forEach (_st7 get "regions");
[_p7, Occupants, _op7, []] call A3U_ASE_fnc_baseCritCheck;
["T615 an empty region ledger refuses", (call _lastCrit) == "budget"] call ASET_fnc_check;
A3U_ASE_budgets = false;
[_p7 vectorAdd [2000, 2000, 0], Occupants, "", []] call A3U_ASE_fnc_baseCritCheck;
["T616 a loss far from any site has no site", (call _lastCrit) == "no site"] call ASET_fnc_check;
if (_ssNil) then { A3A_supportStrikes = nil };
A3U_ASE_autoQRF = false;
_st7 set ["lastCrit", ["", "untouched"]];
[_p7, Occupants, _op7, []] call A3U_ASE_fnc_baseCritCheck;
["T617 autoQRF off: nothing evaluated", (call _lastCrit) == "untouched"] call ASET_fnc_check;
garrison setVariable [_op7, _garBefore];
spawner setVariable [_op7, _spBefore];
(_r7 get "baseDamage") deleteAt _op7;
_st7 set ["baseQRF", createHashMap];

// restore
A3U_ASE_ladder = true; A3U_ASE_heat = true; A3U_ASE_budgets = true; A3U_ASE_stealth = true; A3U_ASE_domains = true;
A3U_ASE_perfPatrols = true; A3U_ASE_autoQRF = true;

// ===================================================================== Phase 8: LLM advisor bridge
A3U_ASE_ladder = false; A3U_ASE_heat = false; A3U_ASE_budgets = false; A3U_ASE_stealth = false; A3U_ASE_domains = false; A3U_ASE_autoQRF = false;
A3U_ASE_llm = true;
A3U_ASE_llmUnlocked = nil;
["T719 advisor locked: the checkbox alone never asks", !([[serverTime, "KILL_VEH", [0,0], east, 1, 1, "r0", "test", [0,0]], [[2, 110], [3, 200]], 3, [0]] call A3U_ASE_fnc_llmRequest)] call ASET_fnc_check;
A3U_ASE_llmUnlocked = true;
A3U_ASE_testNoDispatch = true;
A3U_ASE_llmTimeout = 3; A3U_ASE_llmInterval = 10; A3U_ASE_llmMaxPerHour = 12; A3U_ASE_llmMaxTokens = 200;
private _st8 = A3U_ASE_state;
private _llm8 = _st8 get "llm";
private _savedPool8 = missionNamespace getVariable ["A3A_resourcesDefenceOcc", "ASET_nil"];
A3A_resourcesDefenceOcc = 1000;
private _op8 = (outposts select { sidesX getVariable [_x, sideUnknown] == Occupants }) select 0;
private _r8 = [_op8] call A3U_ASE_fnc_regionOf;
private _rec8 = [serverTime, "KILL_VEH", markerPos _op8, Occupants, 1, 1, _r8, "test", []];
private _opts8 = [[3, 220], [2, 110]];
private _mkEntry = { [_rec8, 3, 220] call A3U_ASE_fnc_reserveResponse };
private _fresh = { _llm8 set ["pending", createHashMap]; _llm8 set ["calls", []]; _llm8 set ["last", createHashMap]; _llm8 deleteAt "lastDecision" };
private _decision = { _llm8 getOrDefault ["lastDecision", []] };

["T700 advisor functions and settings", !isNil "A3U_ASE_fnc_llmResolve" && { (missionNamespace getVariable ["A3U_ASE_llmModel", ""]) isEqualTo "openai/gpt-4o-mini" }] call ASET_fnc_check;

private _ver = ("ase_llm" callExtension ["version", []]) param [0, ""];
private _hasDll = _ver isNotEqualTo "";
format ["ase_llm extension: '%1'", _ver] call ASET_fnc_log;

// prompt: valid JSON shape with the options and the default
private _prompt = [_rec8, _opts8, 3] call A3U_ASE_fnc_llmPrompt;
format ["prompt: %1", _prompt] call ASET_fnc_log;
["T701 prompt lists the options and the default", ("""id"":""r3""" in _prompt) && { """id"":""r2""" in _prompt } && { """default"":""r3""" in _prompt } && { (_prompt select [0, 1]) == "{" }] call ASET_fnc_check;

// validation (A3U_ASE_fnc_llmResolve) on hand-made pending requests
call _fresh;
private _e = call _mkEntry;
(_llm8 get "pending") set ["v1", [_e, _rec8, _opts8, 3]];
["v1", "r2", "", "0.90"] call A3U_ASE_fnc_llmResolve;
["T702 a valid other option is taken (rung, hold and duration updated)", (call _decision) isEqualTo ["v1", 2, "chosen"] && { (_e select 1) == 2 } && { (_e select 7) == 110 } && { !("v1" in (_llm8 get "pending")) }] call ASET_fnc_check;
_e = call _mkEntry;
(_llm8 get "pending") set ["v2", [_e, _rec8, _opts8, 3]];
["v2", "r4", "", "0.90"] call A3U_ASE_fnc_llmResolve;
["T703 an option the planner did not offer is refused", ((call _decision) select 1) == 3 && { (_e select 1) == 3 }] call ASET_fnc_check;
_e = call _mkEntry;
(_llm8 get "pending") set ["v3", [_e, _rec8, [[3, 220], [4, 5000]], 3]];
["v3", "r4", "", "0.90"] call A3U_ASE_fnc_llmResolve;
["T704 an option no longer affordable is refused", ((call _decision) select 1) == 3 && { "affordable" in ((call _decision) select 2) }] call ASET_fnc_check;
_e = call _mkEntry;
(_llm8 get "pending") set ["v4", [_e, _rec8, _opts8, 3]];
["v4", "", "timeout"] call A3U_ASE_fnc_llmResolve;
["v4", "r2", "", "0.90"] call A3U_ASE_fnc_llmResolve;
["T705 timeout -> default, and the late reply is dropped", (call _decision) isEqualTo ["v4", 3, "timeout"] && { (_e select 1) == 3 }] call ASET_fnc_check;
["ase_llm", "result", "not an array"] call A3U_ASE_fnc_llmCallback;
["ase_llm", "error", "[""v9"",""x""]"] call A3U_ASE_fnc_llmCallback;
["T706 malformed and unknown callbacks change nothing", ((call _decision) select 0) == "v4"] call ASET_fnc_check;

// no extension or no key: the advisor declines and the caller dispatches at once
call _fresh;
A3U_ASE_llmReady = nil;
A3U_ASE_llmModel = "openai/gpt-4o-mini";
private _took = [_rec8, _opts8, 3, call _mkEntry] call A3U_ASE_fnc_llmRequest;
format ["no key: took %1 ready %2", _took, A3U_ASE_llmReady] call ASET_fnc_log;
["T707 without the DLL or a key the deterministic plan is used at once", !_took && { !A3U_ASE_llmReady }] call ASET_fnc_check;

if (!_hasDll) then { "T710-T716 skipped: ase_llm extension not built" call ASET_fnc_log } else {
    // full asynchronous loop through the real extension in its test mode
    A3U_ASE_llmReady = nil;
    A3U_ASE_llmModel = "ase-test/choice:r2";
    call _fresh;
    _e = call _mkEntry;
    _took = [_rec8, _opts8, 3, _e] call A3U_ASE_fnc_llmRequest;
    private _t0 = diag_tickTime;
    waitUntil { sleep 0.1; (call _decision) isNotEqualTo [] || { diag_tickTime - _t0 > 6 } };
    format ["async: took %1 decision %2 after %3 s", _took, call _decision, (diag_tickTime - _t0) toFixed 1] call ASET_fnc_log;
    ["T710 queued, answered through ExtensionCallback, choice applied", _took && { ((call _decision) select 1) == 2 } && { (_e select 1) == 2 }] call ASET_fnc_check;
    _took = [_rec8, _opts8, 3, call _mkEntry] call A3U_ASE_fnc_llmRequest;
    ["T711 per-region interval", !_took] call ASET_fnc_check;
    {
        _x params ["_model", "_want", "_tag"];
        A3U_ASE_llmModel = _model;
        call _fresh;
        _e = call _mkEntry;
        [_rec8, _opts8, 3, _e] call A3U_ASE_fnc_llmRequest;
        _t0 = diag_tickTime;
        waitUntil { sleep 0.1; (call _decision) isNotEqualTo [] || { diag_tickTime - _t0 > 8 } };
        format ["%1: %2", _model, call _decision] call ASET_fnc_log;
        [_tag, ((call _decision) select 1) == 3 && { _want in ((call _decision) select 2) }] call ASET_fnc_check;
    } forEach [
        ["ase-test/error", "error", "T712 extension error -> default"],
        ["ase-test/garbage", "invalid json", "T713 invalid model output -> default"],
        ["ase-test/choice:r7", "not an option", "T714 invented option -> default"],
        ["ase-test/hang", "timeout", "T715 no answer -> default after the timeout"]
    ];
    call _fresh;
    _llm8 set ["calls", [serverTime, serverTime, serverTime, serverTime, serverTime, serverTime, serverTime, serverTime, serverTime, serverTime, serverTime, serverTime]];
    A3U_ASE_llmModel = "ase-test/choice:r2";
    _took = [_rec8, _opts8, 3, call _mkEntry] call A3U_ASE_fnc_llmRequest;
    ["T716 hourly limit", !_took] call ASET_fnc_check;
};

call _fresh;
["T718 a single option is never offered", !([_rec8, [[2, 110]], 2, call _mkEntry] call A3U_ASE_fnc_llmRequest) && { (_llm8 get "calls") isEqualTo [] }] call ASET_fnc_check;
A3U_ASE_llm = false;
["T717 llm flag off: never asked", !([_rec8, _opts8, 3, call _mkEntry] call A3U_ASE_fnc_llmRequest) && { (_llm8 get "calls") isEqualTo [] }] call ASET_fnc_check;
A3U_ASE_llmUnlocked = nil;

// restore
_st8 set ["activeResponses", []];
{ _y set ["cooldowns", createHashMap] } forEach (_st8 get "regions");
A3A_resourcesDefenceOcc = [_savedPool8, nil] select (_savedPool8 isEqualTo "ASET_nil");
A3U_ASE_testNoDispatch = nil; A3U_ASE_llmModel = "openai/gpt-4o-mini"; A3U_ASE_llmReady = nil;
A3U_ASE_ladder = true; A3U_ASE_heat = true; A3U_ASE_budgets = true; A3U_ASE_stealth = true; A3U_ASE_domains = true; A3U_ASE_autoQRF = true;

// leave the server as upstream again
call ASET_fnc_reset;
A3U_ASE_enabled = false;
format ["DONE pass=%1 fail=%2", ASET_pass, ASET_fail] call ASET_fnc_log;
