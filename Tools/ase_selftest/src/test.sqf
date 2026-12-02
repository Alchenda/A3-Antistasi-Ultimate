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
A3U_ASE_ladder = false;
private _st2 = A3U_ASE_state;
private _clearInc = { _st2 set ["incidents", []] };
private _lastInc = { private _l = _st2 get "incidents"; _l param [count _l - 1, []] };
["T100 incident table has 14 types", count (call A3U_ASE_fnc_incidentTypes) == 14] call ASET_fnc_check;

call _clearInc;
private _rec = ["KILL_INF", [3000, 3000, 0], Occupants, 1, "test"] call A3U_ASE_fnc_reportIncident;
["T101 incident recorded", count _rec == 8 && { count (_st2 get "incidents") == 1 } && { (_rec select 6) isNotEqualTo "" }] call ASET_fnc_check;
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

// leave the server as upstream again
call ASET_fnc_reset;
A3U_ASE_enabled = false;
format ["DONE pass=%1 fail=%2", ASET_pass, ASET_fail] call ASET_fnc_log;
