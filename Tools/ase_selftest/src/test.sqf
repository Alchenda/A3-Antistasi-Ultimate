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

// leave the server as upstream again
call ASET_fnc_reset;
A3U_ASE_enabled = false;
format ["DONE pass=%1 fail=%2", ASET_pass, ASET_fail] call ASET_fnc_log;
