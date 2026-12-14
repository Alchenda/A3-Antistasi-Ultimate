// Tactical brain runtime self-test - dev tool, NOT part of the mod (lives in Tools/, never built into @A3A-Plus).
// Run via Tools/tacai_selftest/run_selftest.ps1. Runs at the Antistasi setup screen on a local dedicated
// server: spawns throw-away vanilla squads and drives the real functions on the real engine.
TACT_pass = 0; TACT_fail = 0;
TACT_fnc_log = { diag_log text ("[TACTEST] " + _this) };
TACT_fnc_check = {
    params ["_name", "_cond"];
    if (!isNil "_cond" && { _cond isEqualTo true }) then { TACT_pass = TACT_pass + 1; ("PASS " + _name) call TACT_fnc_log }
    else { TACT_fail = TACT_fail + 1; ("FAIL " + _name + " -> " + (if (isNil "_cond") then { "nil" } else { str _cond })) call TACT_fnc_log };
};

"waiting for adminwait" call TACT_fnc_log;
waitUntil { sleep 1; !isNil "A3A_startupState" && { A3A_startupState isEqualTo "adminwait" } };
sleep 3;
"start" call TACT_fnc_log;

// ---------------------------------------------------------------------------------------------
// 1. everything is registered and compiled
// ---------------------------------------------------------------------------------------------
private _fns = ["tacAmbush", "tacAssault", "tacAssess", "tacBrain", "tacContactDrill", "tacDangerReact", "tacFindCover",
    "tacFlank", "tacHide", "tacHold", "tacMove", "tacRadioReceive", "tacRadioReport", "tacReinforce", "tacRelease",
    "tacSearch", "tacSelect", "tacSettle", "tacSuppress", "tacSuppressFire", "tacTakeCover", "tacTraits", "tacUnits",
    "tacVehicle", "tacWake", "tacWithdraw"];
private _missing = _fns select { isNil ("A3A_fnc_" + _x) };
[format ["T01 all %1 functions compiled (missing: %2)", count _fns, _missing], _missing isEqualTo []] call TACT_fnc_check;
["T02 tunables declared", (missionNamespace getVariable ["A3U_tacticalAI_brain", "unset"]) isEqualTo true
    && { (missionNamespace getVariable ["A3U_brain_commitTime", -1]) == 25 }
    && { (missionNamespace getVariable ["A3U_radio_rangeBackpack", -1]) == 2000 }
    && { (missionNamespace getVariable ["A3U_danger_proneTime", -1]) == 6 }] call TACT_fnc_check;

format ["globals at the setup screen (true = undefined): allMachineGuns %1, A3A_smokeMuzzleHM %2, A3A_faction_all %3, antennas %4, sidesX %5, radioSoundsIn %6, allBackpacksRadio %7, dummyNVGs %8, allSmokeGrenades %9",
    isNil "allMachineGuns", isNil "A3A_smokeMuzzleHM", isNil "A3A_faction_all", isNil "antennas", isNil "sidesX", isNil "radioSoundsIn", isNil "allBackpacksRadio", isNil "dummyNVGs", isNil "allSmokeGrenades"] call TACT_fnc_log;
// read by the pre-existing smoke routines the tactics reuse; only set up once a campaign is running
if (isNil "A3A_smokeMuzzleHM") then { A3A_smokeMuzzleHM = createHashMap };
if (isNil "allSmokeGrenades") then { allSmokeGrenades = ["SmokeShell"] };
// campaign globals the pre-existing code under test reads (PATCOM enemy sides, soldier roles)
if (isNil "gameMode") then { gameMode = 1 };
if (isNil "allMachineGuns") then { allMachineGuns = ["arifle_MX_SW_F", "LMG_Mk200_F", "LMG_Zafir_F", "LMG_03_F"] };
if (isNil "allSniperRifles") then { allSniperRifles = ["srifle_LRR_F", "srifle_GM6_F"] };

// deterministic decisions for the test
A3U_brain_fuzz = 0;
A3U_brain_debug = true;
A3U_radio_delay = 1;

// ---------------------------------------------------------------------------------------------
// 2. two real squads on dry land near an outpost
// ---------------------------------------------------------------------------------------------
// The site has to give the two squads a line of sight (a squad that never sees its enemy forgets
// a revealed one after PATCOM_TARGET_TIME, and the later checks then test nothing), and the
// positions derived from it must be on land.
private _p = [0, 0, 0];
private _siteTries = 0;
private _siteView = 0;
private _siteOk = false;
// sea within the ground the test uses: around the squad's start and around the enemy's
private _fnc_siteWater = {
    params ["_c"];
    private _n = 0;
    {
        private _r = _x;
        for "_b" from 0 to 337.5 step 22.5 do { if (surfaceIsWater (_c getPos [_r, _b])) then { _n = _n + 1 } };
    } forEach [60, 120, 180, 250, 330];
    private _e = _c getPos [150, 0];
    for "_b" from 0 to 315 step 45 do { if (surfaceIsWater (_e getPos [90, _b])) then { _n = _n + 1 } };
    _n
};
private _fixedSite = missionNamespace getVariable ["TACT_fixedSite", []];      // to re-run one particular spot
while { !_siteOk && { _siteTries < 60 } && { _fixedSite isEqualTo [] } } do {
    _siteTries = _siteTries + 1;
    _p = [markerPos (outposts select (_siteTries % (count outposts))), 150, 900, 15, 0, 0.3, 0] call BIS_fnc_findSafePos;
    _p = [_p select 0, _p select 1, 0];
    private _e = _p getPos [150, 0];
    private _a = _p getPos [260, 40];
    private _n = _p getPos [320, 200];
    _siteView = [objNull, "VIEW"] checkVisibility [AGLToASL [_p select 0, _p select 1, 1.6], AGLToASL [_e select 0, _e select 1, 1.6]];
    _siteOk = _siteView > 0.6
        && { !surfaceIsWater _e } && { !surfaceIsWater _a } && { !surfaceIsWater _n }
        && { ([110, -110, 160, -160] findIf { !surfaceIsWater (_a getPos [140, (_a getDir _p) + _x]) }) != -1 }
        && { ([_p] call _fnc_siteWater) == 0 };
};
if (_fixedSite isNotEqualTo []) then { _p = +_fixedSite };
format ["test position %1 (pick %2, suitable %3, view to the enemy position %4, sea samples around it %5 of 88)", _p, _siteTries, _siteOk, _siteView, [_p] call _fnc_siteWater] call TACT_fnc_log;

private _fnc_squad = {
    params ["_side", "_classes", "_pos"];
    private _g = createGroup [_side, true];
    {
        private _spot = _pos getPos [3 * _forEachIndex, 90];
        private _u = _g createUnit [_x, [_spot select 0, _spot select 1, 0], [], 0, "NONE"];
        _u allowDamage false;
    } forEach _classes;
    _g
};
private _fnc_patcom = {
    params ["_g", "_type", "_centre"];
    _g setVariable ["PATCOM_Controlled", true];
    _g setVariable ["PATCOM_Patrol_Params", [_type, 25, 100, 250, true, _centre, false]];
    _g setVariable ["PATCOM_Patrol_Home", _centre];
    _g setVariable ["PATCOM_Group_State", "CALM"];
    _g setVariable ["PATCOM_Previous_Orders", ""];
    _g setVariable ["PATCOM_Combat_Modes_Set", false];
};

private _grpO = [Occupants, ["B_Soldier_TL_F", "B_soldier_AR_F", "B_soldier_LAT_F", "B_Soldier_F", "B_Soldier_F", "B_Soldier_F", "B_medic_F"], _p] call _fnc_squad;
private _ep = _p getPos [150, 0];
_ep = [_ep select 0, _ep select 1, 0];
private _grpR = [teamPlayer, ["I_G_Soldier_TL_F", "I_G_Soldier_F", "I_G_Soldier_F", "I_G_Soldier_AR_F"], _ep] call _fnc_squad;
[_grpO, "Patrol_Area", _p] call _fnc_patcom;
{ _grpO reveal [_x, 4] } forEach (units _grpR);
sleep 3;

TACT_fnc_state = {
    params ["_label", "_grpO", "_grpR", "_p", "_ep"];
    private _s = [_grpO] call A3A_fnc_tacAssess;
    private _l = leader _grpO;
    private _el = [_grpO] call A3A_fnc_tacUnits;
    format ["state at %1: assessed enemies %2 at %3 m (threat %4 m from home, leash %5), maneuver element %6, squad fleeing %7, enemy fleeing %8, enemy moved %9 m from its start, squad leader %10 m from his, true range %11 m, seconds since each enemy was last seen %12",
        _label, _s get "enemyCount", round (_s get "dist"), round (_s get "threatHomeDist"), round (_s get "leash"), count (_el select 3),
        { fleeing _x } count (units _grpO), { fleeing _x } count (units _grpR),
        (units _grpR) apply { round (_x distance2D _ep) }, round (_l distance2D _p), round (_l distance2D (leader _grpR)),
        (units _grpR) apply { round (time - ((_l targetKnowledge _x) select 2)) }] call TACT_fnc_log;
};

// ---------------------------------------------------------------------------------------------
// 3. traits, elements, assessment
// ---------------------------------------------------------------------------------------------
private _tr = [_grpO] call A3A_fnc_tacTraits;
["T10 traits built", !isNil "_tr" && { (_tr get "role") isEqualTo "PATROL" } && { (_tr get "aggression") > 0 } && { (_tr get "aggression") < 1 } && { (_tr get "strength0") == 7 }] call TACT_fnc_check;
["T11 traits are stable", ([_grpO] call A3A_fnc_tacTraits) isEqualTo _tr] call TACT_fnc_check;

private _el = [_grpO] call A3A_fnc_tacUnits;
format ["elements: fighters %1 fixed %2 fire %3 move %4", count (_el select 0), count (_el select 1), count (_el select 2), count (_el select 3)] call TACT_fnc_log;
format ["roles: %1", (units _grpO) apply { _x getVariable ["typeOfSoldier", "?"] }] call TACT_fnc_log;
["T12 elements: leader, MG, AT and medic form the base of fire, riflemen maneuver", count (_el select 0) == 7 && { count (_el select 2) == 4 } && { count (_el select 3) == 3 } && { (leader _grpO) in (_el select 2) }] call TACT_fnc_check;

private _sit = [_grpO] call A3A_fnc_tacAssess;
["T13 assessment returned", !isNil "_sit" && { _sit isEqualType createHashMap }] call TACT_fnc_check;
format ["assess: enemies %1 dist %2 ratio %3 conf %4 strength %5 visible %6 underFire %7 initiative %8 radio %9 buildingsNear %10",
    _sit get "enemyCount", round (_sit get "dist"), _sit get "ratio", _sit get "conf", _sit get "strength", _sit get "visible", _sit get "underFire", _sit get "initiative", _sit get "radio", _sit get "buildingsNear"] call TACT_fnc_log;
["T14 revealed enemies are counted", (_sit get "enemyCount") >= 1] call TACT_fnc_check;
["T15 believed distance is sane", (_sit get "dist") > 60 && { (_sit get "dist") < 300 }] call TACT_fnc_check;
["T16 threat position is 3D", count (_sit get "threatPos") == 3] call TACT_fnc_check;
format ["launchers [canAT, canAA]: %1; haveAT %2 haveMG %3", (units _grpO) apply { _x getVariable ["A3A_tacLauncher", "?"] }, _sit get "haveAT", _sit get "haveMG"] call TACT_fnc_log;
["T17 the light AT man is recognised by his ammunition (the soldier type calls him AAMan)", (_sit get "haveAT") && { (((units _grpO) select 2) getVariable ["A3A_tacLauncher", []]) isEqualTo [true, true] } && { (((units _grpO) select 3) getVariable ["A3A_tacLauncher", []]) isEqualTo [false, false] }] call TACT_fnc_check;
["T18 the machine gunner is recognised", _sit get "haveMG"] call TACT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 4. decisions (pure scoring, fuzz off)
// ---------------------------------------------------------------------------------------------
_tr set ["aggression", 0.5];
_tr set ["discipline", 0.5];
private _base = +_sit;
{ _base set _x } forEach [
    ["enemyCount", 3], ["dist", 150], ["ratio", 1], ["conf", 1], ["armor", objNull], ["air", objNull], ["armorDist", 1e6], ["airDist", 1e6],
    ["haveAT", false], ["haveMG", true], ["visible", true], ["enemyInBuilding", false], ["underFire", true], ["initiative", false],
    ["unknown", false], ["reinforcing", false], ["vehicleMode", false], ["role", "PATROL"], ["homeDist", 0], ["threatHomeDist", 150],
    ["leash", 500], ["losses", 0], ["moveCount", 4], ["buildingsNear", 0], ["night", false]
];
private _fnc_decide = {
    params ["_over", ["_current", ""], ["_elapsed", 1e6], ["_done", false]];
    private _s = +_base;
    { _s set _x } forEach _over;
    [_grpO, _s, _current, _elapsed, _done] call A3A_fnc_tacSelect
};
private _someEnemy = (units _grpR) select 0;

["T20 mounted leader -> VEHICLE", ([[["vehicleMode", true]]] call _fnc_decide) isEqualTo "VEHICLE"] call TACT_fnc_check;
["T21 no enemy, radio report -> REINFORCE", ([[["enemyCount", 0], ["reinforcing", true]]] call _fnc_decide) isEqualTo "REINFORCE"] call TACT_fnc_check;
["T21b enemy known only from a report, still far -> REINFORCE", ([[["reinforcing", true], ["dist", 400], ["underFire", false], ["initiative", true]]] call _fnc_decide) isEqualTo "REINFORCE"] call TACT_fnc_check;
["T21c responder close to the fight -> fights, no longer REINFORCE", ([[["reinforcing", true], ["dist", 100]]] call _fnc_decide) isNotEqualTo "REINFORCE"] call TACT_fnc_check;
["T21d mounted responder -> REINFORCE before VEHICLE", ([[["reinforcing", true], ["dist", 400], ["vehicleMode", true]]] call _fnc_decide) isEqualTo "REINFORCE"] call TACT_fnc_check;
["T22 no enemy, unseen shooter -> HOLD", ([[["enemyCount", 0], ["unknown", true]]] call _fnc_decide) isEqualTo "HOLD"] call TACT_fnc_check;
["T23 no enemy -> SEARCH", ([[["enemyCount", 0]]] call _fnc_decide) isEqualTo "SEARCH"] call TACT_fnc_check;
["T24 armour, no AT -> HIDE", ([[["armor", _someEnemy], ["armorDist", 200]]] call _fnc_decide) isEqualTo "HIDE"] call TACT_fnc_check;
["T25 armour, with AT -> HIDE as well (the AT men hunt), but it is a choice, not the only option", ([[["armor", _someEnemy], ["armorDist", 200], ["haveAT", true]]] call _fnc_decide) isEqualTo "HIDE"
    && { A3U_brain_biasHIDE = -0.5; private _r = [[["armor", _someEnemy], ["armorDist", 200], ["haveAT", true]]] call _fnc_decide; A3U_brain_biasHIDE = 0; _r isNotEqualTo "HIDE" }] call TACT_fnc_check;
["T25b armour far away is not a reason to hide", ([[["armor", _someEnemy], ["armorDist", 900]]] call _fnc_decide) isNotEqualTo "HIDE"] call TACT_fnc_check;
["T26 aircraft overhead -> HIDE", ([[["air", _someEnemy], ["airDist", 300]]] call _fnc_decide) isEqualTo "HIDE"] call TACT_fnc_check;
["T27 broken -> WITHDRAW", ([[["conf", 0.05]]] call _fnc_decide) isEqualTo "WITHDRAW"] call TACT_fnc_check;
["T28 broken garrison on its own ground -> not WITHDRAW", ([[["conf", 0.05], ["role", "GARRISON"], ["homeDist", 10]]] call _fnc_decide) isNotEqualTo "WITHDRAW"] call TACT_fnc_check;
["T29 even fight at mid range with an MG -> SUPPRESS", ([[]] call _fnc_decide) isEqualTo "SUPPRESS"] call TACT_fnc_check;
["T30 garrison, enemy far -> HOLD", ([[["role", "GARRISON"], ["dist", 300]]] call _fnc_decide) isEqualTo "HOLD"] call TACT_fnc_check;
["T31 un-engaged, disciplined -> AMBUSH", call { _tr set ["discipline", 0.9]; private _r = [[["initiative", true], ["underFire", false], ["dist", 200]]] call _fnc_decide; _tr set ["discipline", 0.5]; _r isEqualTo "AMBUSH" }] call TACT_fnc_check;
["T32 commitment holds the tactic", ([[["dist", 50], ["ratio", 3]], "HOLD", 5] call _fnc_decide) isEqualTo "HOLD"] call TACT_fnc_check;
["T33 armour breaks the commitment", ([[["armor", _someEnemy], ["armorDist", 200]], "HOLD", 5] call _fnc_decide) isEqualTo "HIDE"] call TACT_fnc_check;
["T34 a finished tactic is reconsidered", ([[["dist", 50], ["ratio", 3]], "HOLD", 5, true] call _fnc_decide) isNotEqualTo "HOLD"] call TACT_fnc_check;
_tr set ["aggression", 0.9];
["T35 aggressive, strong, close -> ASSAULT", ([[["dist", 50], ["ratio", 3]]] call _fnc_decide) isEqualTo "ASSAULT"] call TACT_fnc_check;
["T36 aggressive, strong, mid range -> FLANK", ([[["ratio", 2]]] call _fnc_decide) isEqualTo "FLANK"] call TACT_fnc_check;
["T37 no riflemen -> never FLANK", ([[["ratio", 2], ["moveCount", 1]]] call _fnc_decide) isNotEqualTo "FLANK"] call TACT_fnc_check;
["T38 enemy beyond the leash -> no FLANK / ASSAULT", !(([[["ratio", 3], ["threatHomeDist", 900]]] call _fnc_decide) in ["FLANK", "ASSAULT"])] call TACT_fnc_check;
A3U_brain_biasFLANK = -10;
["T39 bias knob removes a tactic", ([[["ratio", 2]]] call _fnc_decide) isNotEqualTo "FLANK"] call TACT_fnc_check;
A3U_brain_biasFLANK = 0;
_tr set ["aggression", 0.5];

// ---------------------------------------------------------------------------------------------
// 5. helpers on the real squad
// ---------------------------------------------------------------------------------------------
private _man = (_el select 3) select 0;
_grpO setVariable ["A3A_tacCoverTaken", []];
private _cover = [_man, _sit get "threatPos", 35, [], true] call A3A_fnc_tacFindCover;
format ["cover for one man: %1", _cover] call TACT_fnc_log;
["T40 cover finder returns a position or nothing", !isNil "_cover" && { _cover isEqualType [] } && { count _cover in [0, 3] }] call TACT_fnc_check;
private _coverHide = [_man, _sit get "threatPos", 45, [], true, "HIDE"] call A3A_fnc_tacFindCover;
["T41 cover finder, hide mode", !isNil "_coverHide" && { _coverHide isEqualType [] }] call TACT_fnc_check;

// If the squad leader has already told somebody to attack a target (he does on some ground, within
// seconds of contact), that man is the hard case: he ignores plain move orders. Prefer him.
private _deadlineA = time + 8;
waitUntil { sleep 1; ((units _grpO) findIf { (currentCommand _x) isEqualTo "ATTACK" }) != -1 || { time > _deadlineA } };
private _onAttack = (units _grpO) select { (currentCommand _x) isEqualTo "ATTACK" && { _x isNotEqualTo (leader _grpO) } };
if (_onAttack isNotEqualTo []) then { _man = _onAttack select 0 };
format ["move test: %1 men on the leader's attack orders; the test man's command is '%2'", count _onAttack, currentCommand _man] call TACT_fnc_log;
private _dest = _man getPos [12, 180];
_dest = [_dest select 0, _dest select 1, 0];
_grpO enableAttack false;                              // as the brain does the moment it takes a group
[_man, _dest, "MIDDLE", _sit get "threatPos", true] call A3A_fnc_tacMove;
["T42 fast move flags the man, drops only the suppression response", (_man getVariable ["A3A_tacMoving", false]) && { !(_man checkAIFeature "SUPPRESSION") } && { _man checkAIFeature "COVER" } && { !isNil { _man getVariable "A3A_tacDest" } }] call TACT_fnc_check;
private _deadline = time + 30;
private _traceM = [];
waitUntil {
    sleep 1;
    [_grpO] call A3A_fnc_tacSettle;
    private _c = currentCommand _man;
    if (_c isEqualTo "") then { _c = "-" };
    _traceM pushBack format ["%1%2", round (_man distance2D _dest), _c select [0, 1]];
    isNil { _man getVariable "A3A_tacDest" } || { time > _deadline }
};
format ["move test: metres to go and command per second %1; destination on water %2, height difference %3 m, expected destination %4", _traceM joinString " ", surfaceIsWater _dest, round (((AGLToASL _dest) select 2) - ((getPosASL _man) select 2)), expectedDestination _man] call TACT_fnc_log;
["T43 the move settles and restores the AI features", isNil { _man getVariable "A3A_tacDest" } && { _man checkAIFeature "COVER" } && { _man checkAIFeature "SUPPRESSION" } && { (_man getVariable ["A3A_tacStance", ""]) isEqualTo "MIDDLE" }] call TACT_fnc_check;
format ["man ended %1 m from the ordered spot (command %2, ready %3, fleeing %4, stance %5, leader command %6)", round (_man distance2D _dest), currentCommand _man, unitReady _man, fleeing _man, unitPos _man, currentCommand (leader _grpO)] call TACT_fnc_log;
["T43b ...and the man really went there (known enemies 150 m away)", (_man distance2D _dest) < 4] call TACT_fnc_check;

_sit = [_grpO] call A3A_fnc_tacAssess;
[_grpO, _sit] call A3A_fnc_tacContactDrill;
["T44 contact drill touches the squad", ((units _grpO) findIf { _x getVariable ["A3A_tacTouched", false] }) != -1] call TACT_fnc_check;
private _nFire = [units _grpO, _sit, true] call A3A_fnc_tacSuppressFire;
format ["suppressive fire ordered for %1 men", _nFire] call TACT_fnc_log;
["T45 suppression helper returns a count", !isNil "_nFire" && { _nFire isEqualType 0 }] call TACT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 6. every tactic runs on the real squad
// ---------------------------------------------------------------------------------------------
private _fnc_run = {
    params ["_name", ["_calls", 2]];
    private _fn = missionNamespace getVariable ("A3A_fnc_" + _name);
    private _before = (units _grpO) apply { [_x, getPosATL _x, _x distance2D _ep] };
    private _st = createHashMap;
    private _ok = true;
    private _results = [];
    for "_i" from 1 to _calls do {
        [_grpO] call A3A_fnc_tacSettle;
        private _r = [_grpO, [_grpO] call A3A_fnc_tacAssess, _st] call _fn;
        if (isNil "_r" || { !(_r isEqualType true) }) then { _ok = false; _results pushBack "nil" } else { _results pushBack _r };
        sleep 2;
    };
    [format ["%1 runs %2", _name, _results], _ok] call TACT_fnc_check;
    TACT_moved = _before apply { round ((_x select 0) distance2D (_x select 1)) };
    TACT_closed = _before apply { round ((_x select 2) - ((_x select 0) distance2D _ep)) };
    format ["%1 over %2 s: each man moved %3 m, closed on the enemy by %4 m", _name, 2 * _calls, TACT_moved, TACT_closed] call TACT_fnc_log;
    _st
};
"T50 tacHold" call TACT_fnc_log; ["tacHold", 8] call _fnc_run;
["T50b holding: nobody leaves the cover radius", ({ _x > 45 } count TACT_moved) == 0 && { ({ _x > 40 } count TACT_closed) == 0 }] call TACT_fnc_check;
"T51 tacSuppress" call TACT_fnc_log; ["tacSuppress", 8] call _fnc_run;
["T51b suppressing: nobody leaves the cover radius", ({ _x > 45 } count TACT_moved) == 0 && { ({ _x > 40 } count TACT_closed) == 0 }] call TACT_fnc_check;
"T52 tacHide" call TACT_fnc_log; ["tacHide"] call _fnc_run;
"T53 tacSearch" call TACT_fnc_log; ["tacSearch"] call _fnc_run;
"T54 tacReinforce" call TACT_fnc_log; ["tacReinforce"] call _fnc_run;
"T55 tacVehicle (on foot: no-op)" call TACT_fnc_log; ["tacVehicle"] call _fnc_run;
"T56 tacAssault" call TACT_fnc_log; ["tacAssault", 3] call _fnc_run;

// staged tactics: walk the stages by ageing the stage clock
private _stF = createHashMap;
_grpO setVariable ["A3A_tacNoFlankUntil", nil];
private _startF = (units _grpO) apply { [_x, getPosATL _x] };
["the flank plan", _grpO, _grpR, _p, _ep] call TACT_fnc_state;
private _f0 = [_grpO, [_grpO] call A3A_fnc_tacAssess, _stF] call A3A_fnc_tacFlank;
format ["flank plan: stage %1 mid %2 flank %3 men %4", _stF getOrDefault ["stage", -1], _stF getOrDefault ["mid", []], _stF getOrDefault ["flank", []], count (_stF getOrDefault ["men", []])] call TACT_fnc_log;
if ((_stF getOrDefault ["stage", -1]) != 1) then {
    private _sF = [_grpO] call A3A_fnc_tacAssess;
    private _lF = _sF get "pos";
    private _tF = _sF get "threatPos";
    private _axF = _lF getDir _tF;
    private _dF = _sF get "dist";
    private _soF = 45 max ((_dF * 0.3) min 80);
    format ["flank not planned: candidate points on water [mid, flank] left %1 right %2; flank points from home %3 m (leash %4); barred until %5 (now %6)",
        [surfaceIsWater (_lF getPos [(_dF * 0.6) max 40, _axF - 55]), surfaceIsWater (_tF getPos [_soF, _axF + 180 - 70])],
        [surfaceIsWater (_lF getPos [(_dF * 0.6) max 40, _axF + 55]), surfaceIsWater (_tF getPos [_soF, _axF + 180 + 70])],
        [round ((_tF getPos [_soF, _axF + 180 - 70]) distance2D (_sF get "home")), round ((_tF getPos [_soF, _axF + 180 + 70]) distance2D (_sF get "home"))],
        _sF get "leash", _grpO getVariable ["A3A_tacNoFlankUntil", 0], time] call TACT_fnc_log;
};
["T60 flank is planned", !isNil "_f0" && { _f0 isEqualTo false } && { (_stF getOrDefault ["stage", -1]) == 1 } && { count (_stF get "flank") == 3 }] call TACT_fnc_check;
sleep 15;
private _menF = _stF getOrDefault ["men", []];
private _movedF = _startF select { (_x select 0) in _menF } apply { round ((_x select 0) distance2D (_x select 1)) };
private _stayedF = _startF select { !((_x select 0) in _menF) } apply { round ((_x select 0) distance2D (_x select 1)) };
format ["flank after 15 s: maneuver element moved %1 m, base of fire moved %2 m", _movedF, _stayedF] call TACT_fnc_log;
["T60b the maneuver element is really on the move", ({ _x > 8 } count _movedF) >= ((count _movedF) / 2) && { _movedF isNotEqualTo [] }] call TACT_fnc_check;
["T60c the base of fire stays put", ({ _x > 40 } count _stayedF) == 0] call TACT_fnc_check;
_stF set ["stageStart", time - 100];
[_grpO, [_grpO] call A3A_fnc_tacAssess, _stF] call A3A_fnc_tacFlank;
["T61 flank stage 1 -> 2", (_stF get "stage") == 2] call TACT_fnc_check;
sleep 2; _stF set ["stageStart", time - 100];
[_grpO, [_grpO] call A3A_fnc_tacAssess, _stF] call A3A_fnc_tacFlank;
["T62 flank stage 2 -> 3 (fire lifted, maneuver element goes in)", (_stF get "stage") == 3] call TACT_fnc_check;
sleep 2; _stF set ["stageStart", time - 100];
private _f3 = [_grpO, [_grpO] call A3A_fnc_tacAssess, _stF] call A3A_fnc_tacFlank;
["T63 flank reports itself finished", !isNil "_f3" && { _f3 isEqualTo true }] call TACT_fnc_check;

["the withdrawal plan", _grpO, _grpR, _p, _ep] call TACT_fnc_state;
private _stW = createHashMap;
private _w0 = [_grpO, [_grpO] call A3A_fnc_tacAssess, _stW] call A3A_fnc_tacWithdraw;
format ["withdraw plan: dest %1 (%2 m from the squad)", _stW getOrDefault ["dest", []], round ((_stW getOrDefault ["dest", _p]) distance2D (getPosATL leader _grpO))] call TACT_fnc_log;
["T64 withdrawal is planned", !isNil "_w0" && { _w0 isEqualTo false } && { (_stW getOrDefault ["stage", -1]) == 1 } && { count (_stW get "dest") == 3 }] call TACT_fnc_check;
private _leadW = (units _grpO) apply { [_x, _x distance2D _ep] };
sleep 20;
private _gainW = _leadW apply { round (((_x select 0) distance2D _ep) - (_x select 1)) };
format ["withdraw after 20 s: distance gained from the enemy per man %1", _gainW] call TACT_fnc_log;
// the first bound is the riflemen only (3 men here); movement under fire is by short rushes
["T64b men are really falling back", ({ _x >= 5 } count _gainW) >= 2] call TACT_fnc_check;
_stW set ["stageStart", time - 100];
[_grpO, [_grpO] call A3A_fnc_tacAssess, _stW] call A3A_fnc_tacWithdraw;
["T65 withdrawal stage 1 -> 2", (_stW get "stage") == 2] call TACT_fnc_check;
[_grpO, 0.1, time] call A3A_fnc_setGroupConfidence;
_stW set ["start", time - 1000];
private _w2 = [_grpO, [_grpO] call A3A_fnc_tacAssess, _stW] call A3A_fnc_tacWithdraw;
["T66 withdrawal finishes, bars a repeat and steadies the group", !isNil "_w2" && { _w2 isEqualTo true } && { (_grpO getVariable ["A3A_tacNoWithdrawUntil", 0]) > time } && { ([_grpO] call A3A_fnc_groupConfidence) > 0.3 }] call TACT_fnc_check;
_grpO setVariable ["A3A_tacNoWithdrawUntil", nil];
[_grpO, 1, time] call A3A_fnc_setGroupConfidence;

private _stA = createHashMap;
private _sitA = [_grpO] call A3A_fnc_tacAssess;
_sitA set ["underFire", false]; _sitA set ["visible", false];
private _a0 = [_grpO, _sitA, _stA] call A3A_fnc_tacAmbush;
["T67 ambush is set and holds fire", !isNil "_a0" && { _a0 isEqualTo false } && { (combatMode _grpO) isEqualTo "GREEN" } && { (_stA getOrDefault ["spring", -1]) > 0 }] call TACT_fnc_check;
_sitA set ["underFire", true];
private _a1 = [_grpO, _sitA, _stA] call A3A_fnc_tacAmbush;
["T68 ambush springs when fired on", !isNil "_a1" && { _a1 isEqualTo true } && { (combatMode _grpO) isEqualTo "RED" } && { _grpO getVariable ["A3A_tacCompromised", false] }] call TACT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 7. release puts everything back
// ---------------------------------------------------------------------------------------------
_grpO setVariable ["A3A_tacBrainActive", true];
[_grpO, false] call A3A_fnc_tacRelease;
["T70 release clears the unit flags", ((units _grpO) findIf { _x getVariable ["A3A_tacTouched", false] || { !isNil { _x getVariable "A3A_tacDest" } } }) == -1] call TACT_fnc_check;
["T71 release restores the AI features", ((units _grpO) findIf { !(_x checkAIFeature "COVER") || { !(_x checkAIFeature "SUPPRESSION") } || { !(_x checkAIFeature "PATH") } }) == -1] call TACT_fnc_check;
["T72 release hands the group back", !(_grpO getVariable ["A3A_tacBrainActive", true]) && { (combatMode _grpO) isEqualTo "YELLOW" } && { !(_grpO getVariable ["PATCOM_Combat_Modes_Set", true]) } && { isNil { _grpO getVariable "A3A_tacCompromised" } }] call TACT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 8. eligibility
// ---------------------------------------------------------------------------------------------
private _grpX = [Occupants, ["B_Soldier_F", "B_Soldier_F"], _p getPos [60, 180]] call _fnc_squad;
["T80 a group PATCOM does not run is refused", !([_grpX, "contact"] call A3A_fnc_tacWake) && { !(_grpX getVariable ["A3A_tacBrainActive", false]) }] call TACT_fnc_check;
[_grpX, "Patrol_Area", _p] call _fnc_patcom;
_grpX setVariable ["A3A_tacWakeCd", nil];
_grpX setVariable ["A3A_AIScriptHandle", 0 spawn { sleep 1 }];
["T81 a group attackDrillAI runs is refused", !([_grpX, "contact"] call A3A_fnc_tacWake)] call TACT_fnc_check;
_grpX setVariable ["A3A_AIScriptHandle", nil];
_grpX setVariable ["A3A_tacWakeCd", nil];
A3U_tacticalAI_brain = false;
["T82 master toggle off refuses", !([_grpX, "contact"] call A3A_fnc_tacWake)] call TACT_fnc_check;
A3U_tacticalAI_brain = true;
_grpX setVariable ["A3A_tacWakeCd", nil];
private _capSaved = A3U_brain_maxActive;
A3U_brain_maxActive = 0;
["T83 the per-machine cap refuses", !([_grpX, "contact"] call A3A_fnc_tacWake)] call TACT_fnc_check;
A3U_brain_maxActive = _capSaved;
{ deleteVehicle _x } forEach (units _grpX);

// ---------------------------------------------------------------------------------------------
// 9. danger reaction wakes the brain; the brain runs live
// ---------------------------------------------------------------------------------------------
{ _grpO reveal [_x, 4] } forEach (units _grpR);
_grpO setVariable ["A3A_tacWakeCd", nil];
private _victim = (units _grpO) select 3;
[_victim, "hit", (units _grpR) select 0] call A3A_fnc_tacDangerReact;
["T90 a hit marks the group and wakes its brain", (_grpO getVariable ["A3A_tacLastHit", -1]) > 0 && { _grpO getVariable ["A3A_tacBrainActive", false] }] call TACT_fnc_check;
["T91 the bearing of the fire is remembered, not the shooter", (_grpO getVariable ["A3A_tacHint", []]) isEqualTypeArray [0, 0]] call TACT_fnc_check;
// a hit puts a man down 6 times in 10, a blast always: the blast is the deterministic one to check
private _victim2 = (units _grpO) select 4;
_victim2 setVariable ["A3A_tacDangerCd", nil];
private _confBefore = [_grpO] call A3A_fnc_groupConfidence;
[_victim2, "explosion", objNull] call A3A_fnc_tacDangerReact;
private _confAfter = [_grpO] call A3A_fnc_groupConfidence;      // read at once: confidence recovers with time
sleep 1;                                                        // the brain this woke runs its contact drill meanwhile
format ["blast: confidence %1 -> %2, stance %3", _confBefore, _confAfter, unitPos _victim2] call TACT_fnc_log;
["T92 a blast puts the man down and knocks the group's confidence", (unitPos _victim2) isEqualTo "Down" && { _confAfter < _confBefore }] call TACT_fnc_check;
private _stampD = _victim2 getVariable ["A3A_tacDangerCd", 0];
[_victim2, "explosion", objNull] call A3A_fnc_tacDangerReact;
["T92b reactions are throttled per man", (_victim2 getVariable ["A3A_tacDangerCd", 0]) isEqualTo _stampD] call TACT_fnc_check;
[_victim2, "hit", (units _grpO) select 0] call A3A_fnc_tacDangerReact;

private _seen = [];
private _until = time + 45;
while { time < _until } do {
    private _t = _grpO getVariable ["A3A_tacTactic", ""];
    if (_t isNotEqualTo "" && { !(_t in _seen) }) then { _seen pushBack _t };
    sleep 1;
};
format ["live brain: tactics seen in 45 s %1, combat mode %2, behaviour %3", _seen, combatMode _grpO, behaviour leader _grpO] call TACT_fnc_log;
["T93 the live brain chose a tactic", _seen isNotEqualTo [] && { (_seen select 0) in ["HOLD", "SUPPRESS", "FLANK", "ASSAULT", "AMBUSH", "HIDE", "WITHDRAW", "SEARCH"] }] call TACT_fnc_check;
["T94 PATCOM stands aside while the brain runs", call { [_grpO] call A3A_fnc_patrolCommander; _grpO getVariable ["A3A_tacBrainActive", false] }] call TACT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 10. radio net
// ---------------------------------------------------------------------------------------------
private _np = _p getPos [320, 200];
_np = [_np select 0, _np select 1, 0];
private _grpN = [Occupants, ["B_Soldier_TL_F", "B_Soldier_F", "B_Soldier_F", "B_Soldier_F"], _np] call _fnc_squad;
[_grpN, "Patrol_Area", _np] call _fnc_patcom;
private _target = (units _grpR) select 0;
format ["neighbour %1 m away knows the target %2 before the report; sender knows it %3", round ((leader _grpN) distance2D (leader _grpO)), _grpN knowsAbout _target, _grpO knowsAbout _target] call TACT_fnc_log;

["before the first report", _grpO, _grpR, _p, _ep] call TACT_fnc_state;
{ _grpO forgetTarget _x } forEach (units _grpR);
sleep 1;
{ _grpO reveal [_x, 4] } forEach (units _grpR);
sleep 1;
["the first report", _grpO, _grpR, _p, _ep] call TACT_fnc_state;
A3U_radio_reinforce = false;
_grpO setVariable ["A3A_tacRadioNext", 0];
private _sent = [_grpO] call A3A_fnc_tacRadioReport;
["T100 a report is transmitted", !isNil "_sent" && { _sent isEqualTo true }] call TACT_fnc_check;
["T101 the report is throttled", !([_grpO] call A3A_fnc_tacRadioReport)] call TACT_fnc_check;
sleep 4;
private _rep = _grpN getVariable ["A3A_tacReport", []];
// the sender reports the targets its leader currently tracks, which need not include any one particular man
private _knownN = (units _grpR) apply { _grpN knowsAbout _x };
format ["neighbour after the report: report %1, knowsAbout per enemy %2", _rep, _knownN] call TACT_fnc_log;
["T102 the neighbour received it", count _rep == 4 && { count (_rep select 0) == 3 }] call TACT_fnc_check;
["T103 shared knowledge is weak and capped", (selectMax _knownN) > 0 && { (selectMax _knownN) <= (A3U_radio_shareMax + 0.01) }] call TACT_fnc_check;
["T104 no response when responding is switched off", !(_grpN getVariable ["A3A_tacBrainActive", false])] call TACT_fnc_check;

// out of range: shouting distance only
private _fp = _p getPos [320, 110];
private _grpF = [Occupants, ["B_Soldier_F", "B_Soldier_F"], [_fp select 0, _fp select 1, 0]] call _fnc_squad;
private _rangeSaved = [A3U_radio_rangePersonal, A3U_radio_rangeBackpack];
A3U_radio_rangePersonal = 100; A3U_radio_rangeBackpack = 100;
_grpO setVariable ["A3A_tacRadioNext", 0];
[_grpO] call A3A_fnc_tacRadioReport;
sleep 4;
["T105 a group out of radio range hears nothing", (_grpF getVariable ["A3A_tacReport", []]) isEqualTo []] call TACT_fnc_check;
A3U_radio_rangePersonal = _rangeSaved select 0; A3U_radio_rangeBackpack = _rangeSaved select 1;

// a dead operator sends nothing
_grpN setVariable ["A3A_tacReport", nil];
A3U_radio_delay = 4;
_grpO setVariable ["A3A_tacRadioNext", 0];
private _savedCaptive = (units _grpO) apply { captive _x };
[_grpO] call A3A_fnc_tacRadioReport;
{ _x setVariable ["incapacitated", true] } forEach (units _grpO);       // canFight false for everybody: the operator "went down"
sleep 6;
{ _x setVariable ["incapacitated", false] } forEach (units _grpO);
["T106 a report dies with its operator", (_grpN getVariable ["A3A_tacReport", []]) isEqualTo []] call TACT_fnc_check;
A3U_radio_delay = 1;

// responding patrol
A3U_radio_reinforce = true;
private _chanceSaved = A3U_radio_reinforceChance;
A3U_radio_reinforceChance = 1;
_grpN setVariable ["A3A_tacReinforceCd", nil];
_grpN setVariable ["A3A_tacWakeCd", nil];
{ _grpN forgetTarget _x } forEach (units _grpR);
// by now the sender has been through a dozen tactics and may have lost sight of the enemy; a group
// that knows of no enemy rightly reports nothing, so put it back in contact first
{ _grpO forgetTarget _x } forEach (units _grpR);
sleep 1;
{ _grpO reveal [_x, 4] } forEach (units _grpR);
sleep 1;
["the responder report", _grpO, _grpR, _p, _ep] call TACT_fnc_state;
_grpO setVariable ["A3A_tacRadioNext", 0];
private _sent2 = [_grpO] call A3A_fnc_tacRadioReport;
private _sitO = [_grpO] call A3A_fnc_tacAssess;
format ["report for the responder test: sent %1, sender knows %2 enemies, believed threat %3 m from the neighbour", _sent2, _sitO get "enemyCount", round ((_sitO get "threatPos") distance2D (leader _grpN))] call TACT_fnc_log;
private _tReport = time;
_deadline = time + 40;
waitUntil { sleep 1; ((leader _grpN) distance2D _np) > 10 || { time > _deadline } };
format ["responder leader was %1 m from his start %2 s after the report was sent (command %3, behaviour %4)", round ((leader _grpN) distance2D _np), round (time - _tReport), currentCommand (leader _grpN), behaviour (leader _grpN)] call TACT_fnc_log;
format ["responder: brain %1 tactic %2 reinforce %3 leader moved to %4 m from its start", _grpN getVariable ["A3A_tacBrainActive", false], _grpN getVariable ["A3A_tacTactic", ""], _grpN getVariable ["A3A_tacReinforce", []], round ((leader _grpN) distance2D _np)] call TACT_fnc_log;
if !(_grpN getVariable ["A3A_tacBrainActive", false]) then {
    private _tN = _sitO get "threatPos";
    private _wN = 0;
    for "_b" from 0 to 330 step 30 do { { if (surfaceIsWater (_tN getPos [_x, _b])) then { _wN = _wN + 1 } } forEach [20, 40, 60] };
    format ["no response: sender to responder %1 m, responder to the reported threat %2 m, sea within 60 m of the reported threat %3 of 36 samples, responder's cooldown %4 (now %5), report it holds %6, its leader fit %7",
        round ((leader _grpO) distance2D (leader _grpN)), round ((leader _grpN) distance2D _tN), _wN,
        _grpN getVariable ["A3A_tacReinforceCd", 0], time, _grpN getVariable ["A3A_tacReport", []], [leader _grpN] call A3A_fnc_canFight] call TACT_fnc_log;
};
["T107 an asked patrol responds under the brain", _grpN getVariable ["A3A_tacBrainActive", false]] call TACT_fnc_check;
["T108 ...with the REINFORCE tactic, toward the reported contact", (_grpN getVariable ["A3A_tacTactic", ""]) isEqualTo "REINFORCE" && { ((leader _grpN) distance2D _np) > 5 } && { ((leader _grpN) distance2D _ep) < (_np distance2D _ep) }] call TACT_fnc_check;
// the fight finds the responder: the report is dropped and it fights with the normal tactics
_grpN setVariable ["A3A_tacLastHit", time];
private _sitN = [_grpN] call A3A_fnc_tacAssess;
["T109 a responder that comes under fire drops the report", !(_sitN get "reinforcing") && { isNil { _grpN getVariable "A3A_tacReinforce" } }] call TACT_fnc_check;
A3U_radio_reinforceChance = _chanceSaved;
// the squads above are still fighting and reporting; the groups created below must not be called
// away by them in the middle of their own checks (a vehicle crew that is asked rightly answers)
A3U_radio_reinforce = false;

// ---------------------------------------------------------------------------------------------
// 11. the real PATCOM path: patrolLoop -> patrolCommander -> brain
// ---------------------------------------------------------------------------------------------
private _lp = _p getPos [120, 270];
_lp = [_lp select 0, _lp select 1, 0];
private _grpL = [Occupants, ["B_Soldier_TL_F", "B_soldier_AR_F", "B_Soldier_F", "B_Soldier_F"], _lp] call _fnc_squad;
[_grpL, "Patrol_Defend", 0, 100, -1, true, _lp, false] call A3A_fnc_patrolLoop;
sleep 2;
["T110 patrolLoop put the group under PATCOM", _grpL getVariable ["PATCOM_Controlled", false]] call TACT_fnc_check;
{ _grpL reveal [_x, 4] } forEach (units _grpR);
private _tickEstimate = round (((count allUnits) / 2) * 1.2);
format ["waiting for a PATCOM tick (about %1 s with %2 units)", _tickEstimate, count allUnits] call TACT_fnc_log;
_deadline = time + _tickEstimate + 30;
waitUntil { sleep 1; { _grpL reveal [_x, 4] } forEach (units _grpR); (_grpL getVariable ["A3A_tacBrainActive", false]) || { time > _deadline } };
["T111 PATCOM handed a group with known enemies to the brain", _grpL getVariable ["A3A_tacBrainActive", false]] call TACT_fnc_check;
sleep 3;
format ["garrison waypoints under the brain: current %1 of %2", currentWaypoint _grpL, count (waypoints _grpL)] call TACT_fnc_log;
["T111b the patrol waypoint no longer pulls the leader away", currentWaypoint _grpL >= count (waypoints _grpL) || { ((waypointPosition [_grpL, currentWaypoint _grpL]) distance2D (leader _grpL)) < 15 }] call TACT_fnc_check;
sleep 12;
private _garTactic = _grpL getVariable ["A3A_tacTactic", ""];
format ["garrison group tactic %1, role %2", _garTactic, ([_grpL] call A3A_fnc_tacTraits) get "role"] call TACT_fnc_log;
["T112 the garrison group fights as a garrison", (([_grpL] call A3A_fnc_tacTraits) get "role") isEqualTo "GARRISON" && { _garTactic isNotEqualTo "" }] call TACT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 12. vehicle crew
// ---------------------------------------------------------------------------------------------
private _vp = _p getPos [90, 180];
private _veh = createVehicle ["B_MRAP_01_hmg_F", [_vp select 0, _vp select 1, 0], [], 0, "NONE"];
_veh allowDamage false;
private _grpV = createVehicleCrew _veh;
{ _x allowDamage false } forEach (units _grpV);
[_grpV, "Patrol_Area", _vp] call _fnc_patcom;
{ _grpV reveal [_x, 4] } forEach (units _grpR);
sleep 3;
private _sitV = [_grpV] call A3A_fnc_tacAssess;
["T120 a mounted leader is assessed as vehicle mode", _sitV get "vehicleMode"] call TACT_fnc_check;
["T121 ...and gets the VEHICLE tactic", ([_grpV, _sitV, "", 1e6, false] call A3A_fnc_tacSelect) isEqualTo "VEHICLE"] call TACT_fnc_check;
private _stV = createHashMap;
private _v0 = [_grpV, _sitV, _stV] call A3A_fnc_tacVehicle;
["T122 the vehicle routine runs", !isNil "_v0" && { _v0 isEqualTo false } && { _stV getOrDefault ["init", false] }] call TACT_fnc_check;
_grpV setVariable ["A3A_tacLastHit", time];
_veh setDamage 0.4;
private _v1 = [_grpV, [_grpV] call A3A_fnc_tacAssess, _stV] call A3A_fnc_tacVehicle;
["T123 a hit vehicle evades (smoke, pull back)", !isNil "_v1" && { (_stV getOrDefault ["evadeCd", 0]) > time }] call TACT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 12b. enemy armour: the squad goes to ground, the AT man hunts
// ---------------------------------------------------------------------------------------------
private _ap = _p getPos [260, 40];
private _apc = createVehicle ["I_APC_Wheeled_03_cannon_F", [_ap select 0, _ap select 1, 0], [], 0, "NONE"];
_apc allowDamage false;
private _grpA = createVehicleCrew _apc;
if ((side _grpA) isNotEqualTo teamPlayer) then {
    private _g2 = createGroup [teamPlayer, true];
    (units _grpA) joinSilent _g2;
    _grpA = _g2;
};
_grpA setCombatMode "BLUE";                         // it is a target, not a participant
{ _x allowDamage false; _x disableAI "TARGET"; _x disableAI "AUTOTARGET"; _x disableAI "MOVE" } forEach (units _grpA);
private _grpH = [Occupants, ["B_Soldier_TL_F", "B_soldier_LAT_F", "B_Soldier_F", "B_Soldier_F"], _p getPos [40, 90]] call _fnc_squad;
[_grpH, "Patrol_Area", _p] call _fnc_patcom;
_grpH reveal [_apc, 4];
sleep 3;
private _sitH = [_grpH] call A3A_fnc_tacAssess;
format ["armour test: apc side %1, armor %2 at %3 m, haveAT %4, enemies %5", side _grpA, _sitH get "armor", round (_sitH get "armorDist"), _sitH get "haveAT", (_sitH get "enemies") apply { _x select 2 }] call TACT_fnc_log;
["T124 a crewed, armed APC is assessed as armour", (_sitH get "armor") isEqualTo _apc && { (_sitH get "armorDist") < 500 }] call TACT_fnc_check;
["T125 the squad decides to go to ground", ([_grpH, _sitH, "", 1e6, false] call A3A_fnc_tacSelect) isEqualTo "HIDE"] call TACT_fnc_check;
private _stH = createHashMap;
[_grpH, _sitH, _stH] call A3A_fnc_tacHide;
private _atMan = (units _grpH) select 1;
private _rifle = (units _grpH) select 2;
private _thH = _sitH get "threatPos";
private _modeH = unitCombatMode _atMan;
format ["armour test: APC on water %1, AT man's fire mode right after the order %2, in the fighting element %3", surfaceIsWater (getPosATL _apc), _modeH, _atMan in (([_grpH] call A3A_fnc_tacUnits) select 0)] call TACT_fnc_log;
format ["armour test: AT man is %1 m from the believed armour, line of sight blocked %2, launcher %3", round (_atMan distance2D _thH), terrainIntersectASL [eyePos _atMan, (AGLToASL _thH) vectorAdd [0, 0, 1.5]], _atMan getVariable ["A3A_tacLauncher", "?"]] call TACT_fnc_log;
if (isNil { _atMan getVariable "A3A_tacDest" }) then {
    private _untilH = time + 6;
    waitUntil { sleep 0.5; (assignedTarget _atMan) isEqualTo _apc || { time > _untilH } };
};
format ["armour test: AT man's assigned target is the APC %1", (assignedTarget _atMan) isEqualTo _apc] call TACT_fnc_log;
format ["armour test: AT man order %1, combat mode %2; rifleman held %3, stance %4; group combat mode %5", _atMan getVariable ["A3A_tacDest", []], unitCombatMode _atMan, _rifle getVariable ["A3A_tacHeld", []], unitPos _rifle, combatMode _grpH] call TACT_fnc_log;
["T126 hiders hold fire, the AT man is weapons-free and hunting", (combatMode _grpH) isEqualTo "GREEN" && { _modeH isEqualTo "RED" } && { !isNil { _atMan getVariable "A3A_tacDest" } || { (assignedTarget _atMan) isEqualTo _apc } }] call TACT_fnc_check;
private _order = _atMan getVariable ["A3A_tacDest", []];
if (_order isNotEqualTo []) then {
    ["T127 the firing point is on the flank of where the armour is believed to be", ((_order select 0) distance2D _apc) < 200 && { ((_order select 0) distance2D _apc) > 80 }] call TACT_fnc_check;
};
_grpH setVariable ["A3A_tacBrainActive", true];
[_grpH, false] call A3A_fnc_tacRelease;
["T128 release takes the AT man off weapons-free", (unitCombatMode _atMan) isEqualTo "YELLOW"] call TACT_fnc_check;
{ deleteVehicle _x } forEach ((units _grpA) + (units _grpH));
deleteVehicle _apc;

// ---------------------------------------------------------------------------------------------
// 13. the fight ends: the brain hands the group back
// ---------------------------------------------------------------------------------------------
A3U_brain_contactTimeout = 8;
A3U_brain_unknownTimeout = 8;
{ deleteVehicle _x } forEach (units _grpR);
sleep 1;
{ private _g = _x; { _g forgetTarget _x } forEach (units _grpR) } forEach [_grpO, _grpL];
_deadline = time + 90;
waitUntil { sleep 2; !(_grpO getVariable ["A3A_tacBrainActive", false]) || { time > _deadline } };
["T130 with the enemy gone the brain releases the group", !(_grpO getVariable ["A3A_tacBrainActive", true])] call TACT_fnc_check;
["T131 ...and leaves no unit flagged or crippled", ((units _grpO) findIf { _x getVariable ["A3A_tacTouched", false] || { !(_x checkAIFeature "COVER") } }) == -1] call TACT_fnc_check;
_deadline = time + 90;
waitUntil { sleep 2; (!(_grpL getVariable ["A3A_tacBrainActive", false]) && { currentWaypoint _grpL < count (waypoints _grpL) }) || { time > _deadline } };
format ["garrison after the hand-back: brain %1, waypoint %2 of %3 named %4, combat mode %5", _grpL getVariable ["A3A_tacBrainActive", false], currentWaypoint _grpL, count (waypoints _grpL), waypointName [_grpL, currentWaypoint _grpL], combatMode _grpL] call TACT_fnc_log;
format ["garrison: PATCOM state %1, its ground on water %2, leader on water %3, enemies PATCOM still sees %4, behaviour %5", _grpL getVariable ["PATCOM_Group_State", "?"], surfaceIsWater _lp, surfaceIsWater (getPosATL leader _grpL), count ([_grpL] call A3A_fnc_patrolGetEnemies), behaviour (leader _grpL)] call TACT_fnc_log;
["T131b PATCOM picks the garrison group up again and lays a fresh waypoint", !(_grpL getVariable ["A3A_tacBrainActive", true]) && { currentWaypoint _grpL < count (waypoints _grpL) }] call TACT_fnc_check;
[_grpN, true] call A3A_fnc_tacRelease;
["T132 an outside release terminates a running brain", !(_grpN getVariable ["A3A_tacBrainActive", true]) && { isNil { _grpN getVariable "A3A_tacBrainHandle" } }] call TACT_fnc_check;

{ { deleteVehicle _x } forEach (units _x) } forEach [_grpO, _grpN, _grpF, _grpL, _grpV];
deleteVehicle _veh;

format ["DONE pass=%1 fail=%2", TACT_pass, TACT_fail] call TACT_fnc_log;
