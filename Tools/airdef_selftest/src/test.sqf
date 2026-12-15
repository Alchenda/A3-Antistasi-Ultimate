// Air missile defence runtime self-test - dev tool, NOT part of the mod (lives in Tools/, never built into @A3A-Plus).
// Run via Tools/airdef_selftest/run_selftest.ps1. Runs at the Antistasi setup screen on a local dedicated server.
// Log lines carry the [TACTEST] tag because the shared runner (Tools/tacai_selftest) greps for it.
AIRT_pass = 0; AIRT_fail = 0;
AIRT_fnc_log = { diag_log text ("[TACTEST] " + _this) };
AIRT_fnc_check = {
    params ["_name", "_cond"];
    if (!isNil "_cond" && { _cond isEqualTo true }) then { AIRT_pass = AIRT_pass + 1; ("PASS " + _name) call AIRT_fnc_log }
    else { AIRT_fail = AIRT_fail + 1; ("FAIL " + _name + " -> " + (if (isNil "_cond") then { "nil" } else { str _cond })) call AIRT_fnc_log };
};

"waiting for adminwait" call AIRT_fnc_log;
waitUntil { sleep 1; !isNil "A3A_startupState" && { A3A_startupState isEqualTo "adminwait" } };
sleep 3;
"start" call AIRT_fnc_log;

// ---------------------------------------------------------------------------------------------
// 1. everything is registered and the tunables exist
// ---------------------------------------------------------------------------------------------
private _fns = ["airCMDeployed", "airDefenceInit", "airMissileCfg", "airMissileEval", "airMissileIncoming", "airMissileSeeker",
    "airMissileSteer", "airMissileTrack", "airThreatCall", "airThreatHUD", "asfContactStep", "asfFight", "asfFightStep", "asfFireControl", "asfLockStep", "decoyIncomingMissile"];
private _missing = _fns select { isNil ("A3A_fnc_" + _x) };
[format ["A01 all %1 functions compiled (missing: %2)", count _fns, _missing], _missing isEqualTo []] call AIRT_fnc_check;
["A02 tunables declared", (missionNamespace getVariable ["A3U_missileDefence_enabled", "unset"]) isEqualTo true
    && { (missionNamespace getVariable ["A3U_missileNotchTime", -1]) == 1.5 }
    && { (missionNamespace getVariable ["A3U_missileHUD_interval", -1]) == 0.5 }
    && { (missionNamespace getVariable ["A3U_airThreatCall_interval", -1]) == 20 }
    && { (missionNamespace getVariable ["A3U_asfLockTime", -1]) == 6 }
    && { count (missionNamespace getVariable ["A3U_asfRadarByTier", []]) == 10 }
    && { count (missionNamespace getVariable ["A3U_asfIRByTier", []]) == 10 }
    && { (missionNamespace getVariable ["A3U_asfFight_enabled", "unset"]) isEqualTo true }
    && { (missionNamespace getVariable ["A3U_asfExtendDist", []]) isEqualTo [4000, 3000] }
    && { (missionNamespace getVariable ["A3U_asfLoseTime", []]) isEqualTo [30, 60] }] call AIRT_fnc_check;
private _cfg = call A3A_fnc_airMissileCfg;
[format ["A03 tunable snapshot has 16 numbers (%1)", _cfg], count _cfg == 16 && { (_cfg findIf { !(_x isEqualType 0) }) == -1 }] call AIRT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 2. the defeat rules, driven with made-up vectors (0.1 s ticks)
// ---------------------------------------------------------------------------------------------
// [seeker, planeLaunched, missilePos, missileVel, aircraftPos, aircraftVel, agl, masked, cmAge, flightTime0, ticks, cfg]
//   -> [reason, tick it ended on, progress, advice]
AIRT_fnc_run = {
    params ["_seeker", "_air", "_mPos", "_mVel", "_vPos", "_vVel", "_agl", "_masked", "_cmAge", "_flight0", "_ticks", "_cfg"];
    private _state = [0, 0, 0, 0];
    private _out = ["", 0, 0, ""];
    for "_i" from 1 to _ticks do {
        private _r = [_seeker, _air, _mPos, _mVel, _vPos, _vVel, _agl, _masked, _cmAge, _flight0 + _i * 0.1, 0.1, _state, _cfg] call A3A_fnc_airMissileEval;
        _out = [_r select 0, _i, _r select 1, _r select 2];
        if ((_r select 0) != "") exitWith {};
    };
    _out
};
// Aircraft at the origin 1000 m up; missile 5 km south of it flying north at 900 m/s.
private _v = [0, 0, 1000];
private _m5 = [0, -5000, 1000];
private _m15 = [0, -1500, 1000];
private _mv = [0, 900, 0];
private _beam = [200, 0, 0];        // flying east: the missile is exactly on the wing
private _hot = [0, -200, 0];        // flying straight at it
private _cold = [0, 200, 0];        // flying straight away from it

private _r = ["RADAR", true, _m5, _mv, _v, _beam, 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["R01 radar: beam + countermeasures breaks the lock after about 1.5 s (%1)", _r], (_r select 0) == "BEAM" && { (_r select 1) >= 14 } && { (_r select 1) <= 17 }] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, _mv, _v, _beam, 1000, false, 100, 0, 30, _cfg] call AIRT_fnc_run;
[format ["R02 radar: beam without countermeasures does nothing, and asks for them (%1)", _r], (_r select 0) == "" && { (_r select 3) == "radar_cm" }] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, _mv, _v, _hot, 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["R03 radar: countermeasures while flying at the missile do nothing, and asks for the turn (%1)", _r], (_r select 0) == "" && { (_r select 3) == "radar_turn" }] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, _mv, _v, [20, 0, 0], 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["R04 radar: a beam flown too slowly does not count (%1)", _r], (_r select 0) == ""] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, _mv, _v, [200 * cos 20, 200 * sin 20, 0], 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["R05 radar: 20 degrees off the beam still counts (%1)", _r], (_r select 0) == "BEAM"] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, _mv, _v, [200 * cos 30, 200 * sin 30, 0], 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["R06 radar: 30 degrees off the beam does not (%1)", _r], (_r select 0) == ""] call AIRT_fnc_check;

_r = ["IR", true, _m5, _mv, _v, _beam, 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["I01 heat seeker: flares at 5 km are wasted, and says to wait (%1)", _r], (_r select 0) == "" && { (_r select 3) == "ir_wait" }] call AIRT_fnc_check;
_r = ["IR", true, _m15, _mv, _v, _beam, 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["I02 heat seeker: flares at 1.5 km while crossing decoy it in under a second (%1)", _r], (_r select 0) == "FLARE" && { (_r select 1) <= 8 }] call AIRT_fnc_check;
_r = ["IR", true, _m15, _mv, _v, _cold, 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["I03 heat seeker: flares while flying straight away do nothing, and asks for the turn (%1)", _r], (_r select 0) == "" && { (_r select 3) == "ir_turn" }] call AIRT_fnc_check;
_r = ["IR", true, [0, -100, 1000], _mv, _v, _beam, 1000, false, 0.5, 0, 30, _cfg] call AIRT_fnc_run;
[format ["I04 heat seeker: inside 150 m it is too late (%1)", _r], (_r select 0) == "" && { (_r select 3) == "late" }] call AIRT_fnc_check;
_r = ["IR", true, _m15, _mv, _v, _beam, 1000, false, 100, 0, 30, _cfg] call AIRT_fnc_run;
[format ["I05 heat seeker: in position without flares asks for them (%1)", _r], (_r select 0) == "" && { (_r select 3) == "ir_cm" }] call AIRT_fnc_check;

_r = ["OTHER", false, _m5, _mv, _v, _hot, 1000, true, 100, 0, 30, _cfg] call AIRT_fnc_run;
[format ["T01 any missile: a second of terrain in the way breaks the lock (%1)", _r], (_r select 0) == "TERRAIN" && { (_r select 1) >= 9 } && { (_r select 1) <= 12 }] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, _mv, _v, _hot, 40, false, 100, 0, 30, _cfg] call AIRT_fnc_run;
[format ["D01 plane-fired: 1.5 s below the clutter altitude loses it (%1)", _r], (_r select 0) == "DECK" && { (_r select 1) >= 14 } && { (_r select 1) <= 17 }] call AIRT_fnc_check;
_r = ["RADAR", false, _m5, _mv, _v, _hot, 40, false, 100, 0, 30, _cfg] call AIRT_fnc_run;
[format ["D02 ground-fired: the clutter rule does not apply (%1)", _r], (_r select 0) == ""] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, [0, 210, 0], _v, _cold, 1000, false, 100, 5, 30, _cfg] call AIRT_fnc_run;
[format ["O01 a missile that stops gaining is written off after 2 s (%1)", _r], (_r select 0) == "OUTRUN" && { (_r select 1) >= 19 } && { (_r select 1) <= 22 }] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, [0, 210, 0], _v, _cold, 1000, false, 100, 0, 30, _cfg] call AIRT_fnc_run;
[format ["O02 but not in the first seconds after launch (%1)", _r], (_r select 0) == ""] call AIRT_fnc_check;
_r = ["RADAR", true, [0, -300, 1000], [0, 210, 0], _v, _cold, 1000, false, 100, 5, 30, _cfg] call AIRT_fnc_run;
[format ["O03 the same thing at close range is reported as a miss (%1)", _r], (_r select 0) == "MISSED"] call AIRT_fnc_check;
_r = ["RADAR", true, _m5, _mv, _v, _hot, 1000, false, 100, 36, 5, _cfg] call AIRT_fnc_run;
[format ["S01 a missile older than the flight limit is spent (%1)", _r], (_r select 0) == "SPENT" && { (_r select 1) == 1 }] call AIRT_fnc_check;
private _cfgOff = +_cfg;
_cfgOff set [9, 0]; _cfgOff set [11, 0]; _cfgOff set [14, 0]; _cfgOff set [15, 0];
// masked, below the clutter altitude, not gaining and 50 s old: every switched-off rule's condition is met
_r = ["RADAR", true, _m5, [0, 210, 0], _v, _cold, 40, true, 100, 50, 30, _cfgOff] call AIRT_fnc_run;
[format ["Z01 a rule switched off with a zero never fires (%1)", _r], (_r select 0) == ""] call AIRT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 3. seeker classification of real ammo
// ---------------------------------------------------------------------------------------------
private _amraam = getText (configFile >> "CfgMagazines" >> "PylonMissile_Missile_AMRAAM_D_INT_x1" >> "ammo");
private _bim = getText (configFile >> "CfgMagazines" >> "PylonRack_Missile_BIM9X_x1" >> "ammo");
[format ["K01 AMRAAM-D (%1) is a radar missile (%2)", _amraam, [_amraam] call A3A_fnc_airMissileSeeker], ([_amraam] call A3A_fnc_airMissileSeeker) == "RADAR"] call AIRT_fnc_check;
[format ["K02 BIM-9X (%1) is a heat seeker (%2)", _bim, [_bim] call A3A_fnc_airMissileSeeker], ([_bim] call A3A_fnc_airMissileSeeker) == "IR"] call AIRT_fnc_check;
{
    format ["seeker of %1: exists %2 -> %3", _x, isClass (configFile >> "CfgAmmo" >> _x), [_x] call A3A_fnc_airMissileSeeker] call AIRT_fnc_log;
} forEach ["M_Titan_AA", "M_Zephyr", "M_Air_AA", "M_Air_AA_MI02", "M_Scalpel_AT", "M_Titan_AT", "ammo_Missile_rim116", "ammo_Missile_mim145", "ammo_Missile_s750", "ammo_Missile_AA_R73", "ammo_Missile_AA_R77"];

// ---------------------------------------------------------------------------------------------
// 4. real jets, real missile
// ---------------------------------------------------------------------------------------------
setViewDistance 8000;
AIRT_fnc_hurt = {
    params ["_veh"];
    private _sum = damage _veh;
    { _sum = _sum + _x } forEach ((getAllHitPointsDamage _veh) param [2, []]);
    _sum
};
// A target flying north, straight and level, with no countermeasures of its own, and a fighter 4 km behind it.
// [mod's defence handlers on the target, fighter limited to one missile, metres behind, target class, fighter attacks on its own]
AIRT_fnc_pair = {
    params ["_withDefence", ["_oneShot", true], ["_sep", 4000], ["_targetClass", "I_Plane_Fighter_04_F"], ["_engage", true]];
    private _tp = [14000, 9000, 1500];
    private _sp = [14000, 9000 - _sep, 1500];
    private _target = createVehicle [_targetClass, _tp, [], 0, "FLY"];
    _target setDir 0; _target setPosASL _tp; _target setVelocityModelSpace [0, 180, 0];
    private _grpT = createVehicleCrew _target;
    _grpT setBehaviourStrong "CARELESS"; _grpT setCombatMode "BLUE";
    { _x disableAI "AUTOTARGET"; _x disableAI "TARGET"; _x allowFleeing 0 } forEach (units _grpT);
    private _wp = _grpT addWaypoint [[14000, 29000, 0], 0];
    _wp setWaypointType "MOVE"; _wp setWaypointSpeed "NORMAL";
    _target flyInHeight 1500;
    { if (_x isKindOf ["CMFlareLauncher", configFile >> "CfgWeapons"]) then { _target removeWeaponTurret [_x, [-1]] } } forEach (weapons _target);

    private _shooter = createVehicle ["B_Plane_Fighter_01_F", _sp, [], 0, "FLY"];
    _shooter setDir 0; _shooter setPosASL _sp; _shooter setVelocityModelSpace [0, 220, 0];
    private _grpS = createVehicleCrew _shooter;
    _shooter flyInHeight 1500;
    _shooter setVehicleRadar 1;
    if (((side _grpS) getFriend (side _grpT)) >= 0.6) then {
        (side _grpS) setFriend [side _grpT, 0];
        (side _grpT) setFriend [side _grpS, 0];
    };

    // the test's own instruments, independent of the mod's handlers
    _shooter setVariable ["AIRT_shots", []];
    _shooter setVariable ["AIRT_oneShot", _oneShot];
    _shooter setVariable ["AIRT_target", _target];
    _shooter addEventHandler ["Fired", {
        params ["_unit", "_weapon", "_muzzle", "_mode", "_ammo", "_magazine", "_projectile"];
        if (_projectile isKindOf "MissileBase") then {
            (_unit getVariable "AIRT_shots") pushBack [_projectile, _ammo, time, _weapon, (missileTarget _projectile) isEqualTo (_unit getVariable "AIRT_target")];
            // one missile per scenario
            if (_unit getVariable "AIRT_oneShot") then { { _unit setAmmoOnPylon [_forEachIndex + 1, 0] } forEach (getPylonMagazines _unit) };
        };
    }];
    _target setVariable ["AIRT_warn", []];
    _target addEventHandler ["IncomingMissile", {
        ((_this select 0) getVariable "AIRT_warn") pushBack [count _this, _this param [4, objNull], time, _this select 1];
    }];
    if (_withDefence) then { [_target] call A3A_fnc_airDefenceInit };

    if (_engage) then {
        _grpS reveal [_target, 4];
        _grpS setBehaviourStrong "COMBAT"; _grpS setCombatMode "RED";
        private _wpS = _grpS addWaypoint [getPosATL _target, 0];
        _wpS setWaypointType "DESTROY"; _wpS waypointAttachVehicle _target;
        _grpS setCurrentWaypoint _wpS;
        { _x doTarget _target; _x doFire _target } forEach (units _grpS);
    };
    [_target, _shooter, _grpT, _grpS]
};
// Wait for the fighter to launch; force the shot if its pilot will not take it. -> [[missile, ammo, time, weapon] or [], forced]
AIRT_fnc_waitShot = {
    params ["_target", "_shooter"];
    private _deadline = time + 50;
    waitUntil { sleep 0.05; (_shooter getVariable "AIRT_shots") isNotEqualTo [] || { time > _deadline } || { !alive _shooter } || { !alive _target } };
    private _forced = false;
    if ((_shooter getVariable "AIRT_shots") isEqualTo [] && { alive _shooter } && { alive _target }) then {
        _forced = true;
        _shooter fireAtTarget [_target, "weapon_AMRAAMLauncher"];
        _deadline = time + 5;
        waitUntil { sleep 0.05; (_shooter getVariable "AIRT_shots") isNotEqualTo [] || { time > _deadline } };
    };
    [(_shooter getVariable "AIRT_shots") param [0, []], _forced]
};
// Follow the missile until it is gone. -> [closest approach (m), samples in which it had the aircraft as target again, lifetime (s)]
AIRT_fnc_follow = {
    params ["_target", "_missile", "_since"];
    private _min = 1e9;
    private _relock = 0;
    private _deadline = time + 60;
    while { alive _missile && { time < _deadline } } do {
        _min = _min min (_missile distance _target);
        if ((missileTarget _missile) isEqualTo _target) then { _relock = _relock + 1 };
        sleep 0.03;
    };
    [round _min, _relock, (round ((time - _since) * 10)) / 10]
};
AIRT_fnc_cleanup = {
    params ["_target", "_shooter"];
    { deleteVehicleCrew _x; deleteVehicle _x } forEach [_target, _shooter];
    sleep 2;
};
private _saved = [A3U_missileDefence_enabled, A3U_airFlareDecoyChance, A3U_airJetLockBreakAlt];

// --- 4a. control: defence off, nothing interferes -------------------------------------------------
A3U_missileDefence_enabled = false; A3U_airFlareDecoyChance = 0;
([true] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
format ["sides: target crew %1, fighter crew %2, friend value %3", side _grpT, side _grpS, (side _grpS) getFriend (side _grpT)] call AIRT_fnc_log;
private _h0 = [_target] call AIRT_fnc_hurt;
([_target, _shooter] call AIRT_fnc_waitShot) params ["_shot", "_forced"];
["E10 control: the fighter launched a missile", _shot isNotEqualTo []] call AIRT_fnc_check;
AIRT_controlHit = false;
if (_shot isNotEqualTo []) then {
    _shot params ["_missile", "_ammo", "_tShot", "_weapon"];
    private _range0 = round (_missile distance _target);
    sleep 0.3;
    private _warn = _target getVariable "AIRT_warn";
    format ["launch: %1 from %2 at %3 m, forced %4, seeker %5, missile local %6, shot parents %7, speed %8 m/s",
        _ammo, _weapon, _range0, _forced, [_ammo] call A3A_fnc_airMissileSeeker, local _missile, getShotParents _missile, round (vectorMagnitude (velocity _missile))] call AIRT_fnc_log;
    format ["launch warning records on the server [parameter count, missile, time, ammo]: %1 (shot at %2)", _warn, _tShot] call AIRT_fnc_log;
    ["E11 the launch warning is raised on the server for an AI shot", _warn isNotEqualTo []] call AIRT_fnc_check;
    ["E12 and it carries the missile object", _warn isNotEqualTo [] && { ((_warn select 0) select 1) isEqualTo _missile }] call AIRT_fnc_check;
    [format ["E13 missileTarget names the aircraft (%1)", missileTarget _missile], (missileTarget _missile) isEqualTo _target] call AIRT_fnc_check;
    ["E14 with the defence off nothing is tracked", (_target getVariable ["A3U_trackedMissiles", []]) isEqualTo []] call AIRT_fnc_check;
    private _speeds = [];
    [_missile, _speeds] spawn { params ["_m", "_s"]; while { alive _m } do { _s pushBack (round (vectorMagnitude (velocity _m))); sleep 1 } };
    private _f = [_target, _missile, _tShot] call AIRT_fnc_follow;
    sleep 1;
    AIRT_controlHit = !alive _target || { (([_target] call AIRT_fnc_hurt) - _h0) > 0.01 };
    format ["control result: aircraft alive %1, damage added %2, closest approach %3 m, missile lifetime %4 s, missile speed each second %5",
        alive _target, ([_target] call AIRT_fnc_hurt) - _h0, _f select 0, _f select 2, _speeds] call AIRT_fnc_log;
    ["E15 control: left alone, the missile hits (otherwise the next checks prove nothing)", AIRT_controlHit] call AIRT_fnc_check;
};
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 4b. defence on, ground-clutter rule forced true at any height: tracker -> rules -> steering ----
A3U_missileDefence_enabled = true; A3U_airFlareDecoyChance = 0; A3U_airJetLockBreakAlt = 100000;
([true] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_h0 = [_target] call AIRT_fnc_hurt;
([_target, _shooter] call AIRT_fnc_waitShot) params ["_shot", "_forced"];
["E20 rule run: the fighter launched a missile", _shot isNotEqualTo []] call AIRT_fnc_check;
if (_shot isNotEqualTo []) then {
    _shot params ["_missile", "_ammo", "_tShot", "_weapon"];
    sleep 0.3;
    format ["launch: %1 at %2 m, forced %3", _ammo, round (_missile distance _target), _forced] call AIRT_fnc_log;
    ["E21 the mod started tracking the missile", _missile in (_target getVariable ["A3U_trackedMissiles", []])] call AIRT_fnc_check;
    private _deadline = time + 5;
    waitUntil { sleep 0.03; !alive _missile || { isNull (missileTarget _missile) } || { time > _deadline } };
    [format ["E22 the rule took the seeker off the aircraft (%1 s after launch, at %2 m)", (round ((time - _tShot) * 10)) / 10, round (_missile distance _target)],
        alive _missile && { isNull (missileTarget _missile) }] call AIRT_fnc_check;
    private _f = [_target, _missile, _tShot] call AIRT_fnc_follow;
    sleep 1.5;
    format ["rule run result: aircraft alive %1, damage added %2, closest approach %3 m, samples with the aircraft as target again %4, missile lifetime %5 s",
        alive _target, ([_target] call AIRT_fnc_hurt) - _h0, _f select 0, _f select 1, _f select 2] call AIRT_fnc_log;
    ["E23 the aircraft was not hit", alive _target && { (([_target] call AIRT_fnc_hurt) - _h0) <= 0.01 }] call AIRT_fnc_check;
    [format ["E23b the missile was turned well clear of the aircraft (closest %1 m)", _f select 0], (_f select 0) > 300] call AIRT_fnc_check;
    [format ["E24 the tracker let go of the missile (%1)", _target getVariable ["A3U_trackedMissiles", []]], (_target getVariable ["A3U_trackedMissiles", []]) isEqualTo []] call AIRT_fnc_check;
};
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 4c. no launch warning at all: the countermeasure sweep finds the missile, AI pilot wins the roll ----
A3U_airJetLockBreakAlt = 70; A3U_airFlareDecoyChance = 1;
([false] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_h0 = [_target] call AIRT_fnc_hurt;
([_target, _shooter] call AIRT_fnc_waitShot) params ["_shot", "_forced"];
["E30 sweep run: the fighter launched a missile", _shot isNotEqualTo []] call AIRT_fnc_check;
if (_shot isNotEqualTo []) then {
    _shot params ["_missile", "_ammo", "_tShot", "_weapon"];
    ["E31 nothing is tracked before countermeasures are reported", (_target getVariable ["A3U_trackedMissiles", []]) isEqualTo []] call AIRT_fnc_check;
    private _deadline = time + 30;
    waitUntil { sleep 0.03; !alive _missile || { (_missile distance _target) < 1000 } || { time > _deadline } };
    format ["countermeasures reported with the missile at %1 m", round (_missile distance _target)] call AIRT_fnc_log;
    [_target] call A3A_fnc_airCMDeployed;
    ["E32 the sweep picked the missile up", _missile in (_target getVariable ["A3U_trackedMissiles", []])] call AIRT_fnc_check;
    _deadline = time + 2;
    waitUntil { sleep 0.03; !alive _missile || { isNull (missileTarget _missile) } || { time > _deadline } };
    [format ["E33 the AI pilot's winning roll took the seeker off the aircraft (at %1 m)", round (_missile distance _target)],
        alive _missile && { isNull (missileTarget _missile) }] call AIRT_fnc_check;
    private _f = [_target, _missile, _tShot] call AIRT_fnc_follow;
    sleep 1.5;
    format ["sweep run result: aircraft alive %1, damage added %2, closest approach %3 m, samples with the aircraft as target again %4, missile lifetime %5 s",
        alive _target, ([_target] call AIRT_fnc_hurt) - _h0, _f select 0, _f select 1, _f select 2] call AIRT_fnc_log;
    ["E34 the aircraft was not hit", alive _target && { (([_target] call AIRT_fnc_hurt) - _h0) <= 0.01 }] call AIRT_fnc_check;
    [format ["E35 even beaten late, the missile passed clear of the aircraft (closest %1 m)", _f select 0], (_f select 0) > 80] call AIRT_fnc_check;
};
[_target, _shooter] call AIRT_fnc_cleanup;


// ---------------------------------------------------------------------------------------------
// 5. the fighter's radar lock, driven with made-up numbers
// ---------------------------------------------------------------------------------------------
// [blocked, degrees off the nose, target height, steps of 0.5 s, starting lock] -> lock after those steps
// (cone 50, clutter 70 m, full speed at 300 m, 6 s to lock, 2 s to lose it)
AIRT_fnc_lock = {
    params ["_blocked", "_off", "_agl", "_steps", ["_lock", 0]];
    for "_i" from 1 to _steps do { _lock = [_lock, 0.5, _blocked, _off, _agl, 50, 70, 300, 6, 2] call A3A_fnc_asfLockStep };
    _lock
};
private _l = [false, 0, 1000, 11] call AIRT_fnc_lock;
[format ["L01 clear, in front, high: not locked after 5.5 s (%1)", _l], _l > 0.85 && { _l < 1 }] call AIRT_fnc_check;
_l = [false, 0, 1000, 13] call AIRT_fnc_lock;
[format ["L02 ... locked by 6.5 s (%1)", _l], _l == 1] call AIRT_fnc_check;
_l = [true, 0, 1000, 20] call AIRT_fnc_lock;
[format ["L03 terrain in the way: no lock ever (%1)", _l], _l == 0] call AIRT_fnc_check;
_l = [false, 60, 1000, 20] call AIRT_fnc_lock;
[format ["L04 target outside the radar cone: no lock ever (%1)", _l], _l == 0] call AIRT_fnc_check;
_l = [false, 0, 60, 20] call AIRT_fnc_lock;
[format ["L05 target in the ground clutter: no lock ever (%1)", _l], _l == 0] call AIRT_fnc_check;
_l = [false, 0, 185, 12] call AIRT_fnc_lock;
[format ["L06 target at half height: the lock builds at half speed (%1 after 6 s)", _l], _l > 0.45 && { _l < 0.55 }] call AIRT_fnc_check;
_l = [true, 0, 1000, 2, 0.9] call AIRT_fnc_lock;
[format ["L07 one second behind terrain drains half a lock (0.9 -> %1)", _l], _l > 0.35 && { _l < 0.45 }] call AIRT_fnc_check;
_l = [true, 0, 1000, 4, 0.9] call AIRT_fnc_lock;
[format ["L08 two seconds drain all of it (%1)", _l], _l == 0] call AIRT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 6. the fighter's weapons discipline on real jets (fn_asfFireControl)
// ---------------------------------------------------------------------------------------------
// The test fighter (default Black Wasp loadout) carries 4 radar missiles and 2 heat seekers on pylons.
A3U_missileDefence_enabled = false; A3U_airFlareDecoyChance = 0;
AIRT_fnc_missilePylons = {
    params ["_plane"];
    private _out = [];
    {
        if (_x != "") then {
            private _ammo = getText (configFile >> "CfgMagazines" >> _x >> "ammo");
            if (getNumber (configFile >> "CfgAmmo" >> _ammo >> "airLock") > 0) then { _out pushBack (_plane ammoOnPylon (_forEachIndex + 1)) };
        };
    } forEach (getPylonMagazines _plane);
    _out
};
// seconds since _t0 of each missile shot, with its seeker and whether it was guided at the aircraft
AIRT_fnc_shotList = {
    params ["_shooter", "_t0"];
    (_shooter getVariable "AIRT_shots") apply { [(round (((_x select 2) - _t0) * 10)) / 10, [_x select 1] call A3A_fnc_airMissileSeeker, _x select 4] }
};

// --- 6a. tier 1: no radar missiles; at 4 km nothing is in reach ------------------------------------
([false, false, 4000] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
_shooter setVariable ["A3U_asfTarget", _target];
private _t0 = time;
[_shooter, 1] spawn A3A_fnc_asfFireControl;
sleep 1;
[format ["F01 tier 1 carries no radar missiles and 2 heat seekers (%1 / %2)", _shooter getVariable ["A3U_asfRadarLeft", "?"], _shooter getVariable ["A3U_asfIRLeft", "?"]],
    (_shooter getVariable ["A3U_asfRadarLeft", -1]) == 0 && { (_shooter getVariable ["A3U_asfIRLeft", -1]) == 2 }] call AIRT_fnc_check;
[format ["F02 every air-to-air pylon is held empty (%1)", [_shooter] call AIRT_fnc_missilePylons], (([_shooter] call AIRT_fnc_missilePylons) findIf { _x != 0 }) == -1] call AIRT_fnc_check;
sleep 11;
[format ["F03 no missile leaves in 12 s at %1 m (%2)", round (_shooter distance _target), [_shooter, _t0] call AIRT_fnc_shotList], (_shooter getVariable "AIRT_shots") isEqualTo []] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 6b. tier 6: 2 radar missiles, lock first, one at a time, a gap between them ---------------------
([false, false, 4000] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
_shooter setVariable ["A3U_asfTarget", _target];
_t0 = time;
[_shooter, 6] spawn A3A_fnc_asfFireControl;
sleep 1;
[format ["F10 tier 6 carries 2 radar missiles and 3 heat seekers, of which the test loadout has 2 (%1 / %2)", _shooter getVariable ["A3U_asfRadarLeft", "?"], _shooter getVariable ["A3U_asfIRLeft", "?"]],
    (_shooter getVariable ["A3U_asfRadarLeft", -1]) == 2 && { (_shooter getVariable ["A3U_asfIRLeft", -1]) == 2 }] call AIRT_fnc_check;
sleep 3;
[format ["F11 no shot while the lock is building (lock %1 after 4 s)", _shooter getVariable ["A3U_asfLock", "?"]],
    (_shooter getVariable "AIRT_shots") isEqualTo [] && { (_shooter getVariable ["A3U_asfLock", 0]) > 0.3 } && { (_shooter getVariable ["A3U_asfLock", 0]) < 1 }] call AIRT_fnc_check;
private _deadline = time + 50;
private _trace = [];
private _nextTrace = 0;
waitUntil {
    sleep 0.2;
    if (time >= _nextTrace) then {
        _nextTrace = time + 4;
        // [seconds, range, degrees the target is off the fighter's nose, lock, own missile still flying, fighter speed, target speed]
        _trace pushBack [round (time - _t0), round (_shooter distance _target), round abs ((((_shooter getRelDir _target) + 180) mod 360) - 180),
            (round ((_shooter getVariable ["A3U_asfLock", 0]) * 100)) / 100, alive (_shooter getVariable ["A3U_asfMissile", objNull]), round speed _shooter, round speed _target];
    };
    count (_shooter getVariable "AIRT_shots") >= 2 || { time > _deadline }
};
format ["tier 6 trace [s, range, off nose, lock, missile flying, fighter km/h, target km/h]: %1", _trace] call AIRT_fnc_log;
sleep 12;
private _list = [_shooter, _t0] call AIRT_fnc_shotList;
format ["tier 6 shots [seconds after start, seeker, guided]: %1; range now %2 m; radar left %3", _list, round (_shooter distance _target), _shooter getVariable ["A3U_asfRadarLeft", "?"]] call AIRT_fnc_log;
["F12 the first shot is a guided radar missile about 6 s in", count _list >= 1 && { ((_list select 0) select 1) == "RADAR" } && { (_list select 0) select 2 } && { ((_list select 0) select 0) >= 5 } && { ((_list select 0) select 0) <= 9 }] call AIRT_fnc_check;
["F13 the second comes at least 15 s after the first, and only after another lock", count _list >= 2 && { (((_list select 1) select 0) - ((_list select 0) select 0)) >= 15 }] call AIRT_fnc_check;
["F14 and there is no third radar missile", ({ (_x select 1) == "RADAR" } count _list) == 2 && { (_shooter getVariable ["A3U_asfRadarLeft", -1]) == 0 }] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 6c. inside 2 km: heat seeker, never a radar missile ---------------------------------------------
([false, false, 1300] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
_shooter setVariable ["A3U_asfTarget", _target];
_t0 = time;
[_shooter, 6] spawn A3A_fnc_asfFireControl;
sleep 12;
_list = [_shooter, _t0] call AIRT_fnc_shotList;
format ["close-in shots [seconds after start, seeker, guided]: %1; range now %2 m", _list, round (_shooter distance _target)] call AIRT_fnc_log;
["F20 inside 2 km the first shot is a guided heat seeker, after its 2 s in front of the fighter", count _list >= 1 && { ((_list select 0) select 1) == "IR" } && { (_list select 0) select 2 } && { ((_list select 0) select 0) >= 1.5 }] call AIRT_fnc_check;
["F21 no radar missile is fired inside 2 km", ({ (_x select 1) == "RADAR" } count _list) == 0 && { (_shooter distance _target) < 2000 }] call AIRT_fnc_check;
["F22 only one missile in 12 s (one in the air, then the gap)", count _list == 1] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 6d. a helicopter never gets a radar missile ------------------------------------------------------
([false, false, 4000, "I_Heli_light_03_dynamicLoadout_F"] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
_shooter setVariable ["A3U_asfTarget", _target];
_t0 = time;
[_shooter, 10] spawn A3A_fnc_asfFireControl;
sleep 1;
[format ["F30 tier 10 carries the full load (%1 radar / %2 heat)", _shooter getVariable ["A3U_asfRadarLeft", "?"], _shooter getVariable ["A3U_asfIRLeft", "?"]],
    (_shooter getVariable ["A3U_asfRadarLeft", -1]) == 4 && { (_shooter getVariable ["A3U_asfIRLeft", -1]) == 2 }] call AIRT_fnc_check;
private _far = true;
private _radarAtHeli = 0;
for "_i" from 1 to 22 do {
    sleep 0.5;
    if ((_shooter distance _target) < 3200) then { _far = false };
    _radarAtHeli = { ([_x select 1] call A3A_fnc_airMissileSeeker) == "RADAR" } count (_shooter getVariable "AIRT_shots");
};
_list = [_shooter, _t0] call AIRT_fnc_shotList;
format ["helicopter shots [seconds after start, seeker, guided]: %1; range now %2 m; lock %3; stayed beyond heat-seeker range %4", _list, round (_shooter distance _target), _shooter getVariable ["A3U_asfLock", "?"], _far] call AIRT_fnc_log;
["F31 no radar missile at a helicopter, and no lock is built on it", _radarAtHeli == 0 && { (_shooter getVariable ["A3U_asfLock", 0]) == 0 }] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 6e. switched off: the engine fires on its own again ---------------------------------------------
A3U_asfFireControl_enabled = false;
([false, false, 4000] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
_shooter setVariable ["A3U_asfTarget", _target];
_t0 = time;
[_shooter, 1] spawn A3A_fnc_asfFireControl;
sleep 5;
_list = [_shooter, _t0] call AIRT_fnc_shotList;
[format ["F40 with the fire control switched off the fighter shoots straight away, as before (%1)", _list], count _list >= 1 && { ((_list select 0) select 0) < 4 }] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;
A3U_asfFireControl_enabled = true;

// ---------------------------------------------------------------------------------------------
// 7. the fighter's fight decisions, driven with made-up numbers (fn_asfContactStep, fn_asfFightStep)
// ---------------------------------------------------------------------------------------------
// contact: [seconds lost so far, step, blocked, height, range, clutter height 70, visual range 1500]
private _c = [5, 1, false, 800, 6000, 70, 1500] call A3A_fnc_asfContactStep;
[format ["C01 in line of sight and above the clutter: in contact at any range (%1)", _c], _c == 0] call AIRT_fnc_check;
_c = [5, 1, false, 50, 3000, 70, 1500] call A3A_fnc_asfContactStep;
[format ["C02 low and beyond visual range: out of sight, the count runs (%1)", _c], _c == 6] call AIRT_fnc_check;
_c = [5, 1, false, 50, 1000, 70, 1500] call A3A_fnc_asfContactStep;
[format ["C03 low but inside visual range: seen (%1)", _c], _c == 0] call AIRT_fnc_check;
_c = [5, 1, true, 800, 1000, 70, 1500] call A3A_fnc_asfContactStep;
[format ["C04 behind terrain: out of sight even high and close (%1)", _c], _c == 6] call AIRT_fnc_check;

// rules: radar range 10 km, merge 2 km, pass 500 m, merge time 30 s, extend to 3.5 km or 30 s, budget 400 s,
//        break off at 0.4 damage, search after 8 s, give up after 45 s
private _rules = [10000, 2000, 500, 30, 3500, 30, 400, 0.4, 8, 45];
// [state, seconds in it, range, been inside pass range, opening, seconds lost, missiles, fight seconds, damage, radar shot possible]
AIRT_fnc_step = {
    params ["_state", "_stateTime", "_dist", ["_inside", false], ["_opening", false], ["_lost", 0], ["_missiles", 4], ["_fightTime", 60], ["_hurt", 0], ["_radarOK", true], ["_r", AIRT_rules]];
    [_state, _stateTime, [_dist, _inside, _opening, _lost, _missiles, _fightTime, _hurt, _radarOK], _r] call A3A_fnc_asfFightStep
};
AIRT_rules = _rules;
private _s = ["INGRESS", 5, 12000] call AIRT_fnc_step;
[format ["S01 beyond radar range it keeps coming (%1)", _s], _s isEqualTo ["INGRESS", ""]] call AIRT_fnc_check;
_s = ["INGRESS", 5, 8000] call AIRT_fnc_step;
[format ["S02 inside radar range with a radar shot: the long shot (%1)", _s], (_s select 0) == "LONGSHOT"] call AIRT_fnc_check;
_s = ["INGRESS", 5, 8000, false, false, 0, 2, 60, 0, false] call AIRT_fnc_step;
[format ["S03 no radar shot possible: it keeps coming (%1)", _s], (_s select 0) == "INGRESS"] call AIRT_fnc_check;
_s = ["LONGSHOT", 5, 1900] call AIRT_fnc_step;
[format ["S04 inside 2 km the close fight starts (%1)", _s], (_s select 0) == "MERGE"] call AIRT_fnc_check;
_s = ["MERGE", 10, 700, true, true] call AIRT_fnc_step;
[format ["S05 a pass - been inside 500 m, now opening - and it runs out (%1)", _s], _s isEqualTo ["EXTEND", "PASS"]] call AIRT_fnc_check;
_s = ["MERGE", 10, 300, true, true] call AIRT_fnc_step;
private _s2 = ["MERGE", 10, 700, false, true] call AIRT_fnc_step;
[format ["S06 still inside 500 m, or never was: no pass yet (%1, %2)", _s, _s2], (_s select 0) == "MERGE" && { (_s2 select 0) == "MERGE" }] call AIRT_fnc_check;
_s = ["MERGE", 31, 900] call AIRT_fnc_step;
[format ["S07 after 30 s in the close fight it runs out anyway (%1)", _s], _s isEqualTo ["EXTEND", "MERGETIME"]] call AIRT_fnc_check;
_s = ["MERGE", 10, 3100, false, true] call AIRT_fnc_step;
[format ["S08 the aircraft got 3 km away from the close fight: it comes back in (%1)", _s], _s isEqualTo ["INGRESS", "SEPARATED"]] call AIRT_fnc_check;
_s = ["EXTEND", 10, 3000] call AIRT_fnc_step;
_s2 = ["EXTEND", 10, 3600] call AIRT_fnc_step;
private _s3 = ["EXTEND", 31, 2000] call AIRT_fnc_step;
[format ["S09 it runs out to 3.5 km or for 30 s, then turns back in (%1, %2, %3)", _s, _s2, _s3], (_s select 0) == "EXTEND" && { _s2 isEqualTo ["INGRESS", "REENGAGE"] } && { _s3 isEqualTo ["INGRESS", "REENGAGE"] }] call AIRT_fnc_check;
_s = ["MERGE", 10, 1800, false, false, 9] call AIRT_fnc_step;
_s2 = ["EXTEND", 10, 3000, false, true, 9] call AIRT_fnc_step;
[format ["S10 9 s out of sight: it goes searching, unless it is running out (%1, %2)", _s, _s2], _s isEqualTo ["SEARCH", "LOST"] && { (_s2 select 0) == "EXTEND" }] call AIRT_fnc_check;
_s = ["SEARCH", 12, 4000, false, false, 20] call AIRT_fnc_step;
_s2 = ["SEARCH", 12, 4000, false, false, 0] call AIRT_fnc_step;
_s3 = ["SEARCH", 37, 4000, false, false, 45] call AIRT_fnc_step;
[format ["S11 searching: still lost it searches on, seen again it attacks, 45 s lost it goes home (%1, %2, %3)", _s, _s2, _s3],
    (_s select 0) == "SEARCH" && { _s2 isEqualTo ["INGRESS", "FOUND"] } && { _s3 isEqualTo ["RTB", "EVADED"] }] call AIRT_fnc_check;
_s = ["INGRESS", 5, 8000, false, false, 0, 0] call AIRT_fnc_step;
_s2 = ["MERGE", 10, 900, false, false, 0, 0] call AIRT_fnc_step;
_s3 = ["MERGE", 10, 700, true, true, 0, 0] call AIRT_fnc_step;
[format ["S12 out of missiles it goes home, but finishes a pass first (%1, %2, %3)", _s, _s2, _s3],
    _s isEqualTo ["RTB", "WINCHESTER"] && { (_s2 select 0) == "MERGE" } && { _s3 isEqualTo ["RTB", "WINCHESTER"] }] call AIRT_fnc_check;
_s = ["INGRESS", 5, 8000, false, false, 0, -1, 60, 0, false] call AIRT_fnc_step;
[format ["S13 a fighter whose missiles are not counted never goes home for lack of them (%1)", _s], (_s select 0) == "INGRESS"] call AIRT_fnc_check;
_s = ["MERGE", 10, 900, false, false, 0, 4, 60, 0.5] call AIRT_fnc_step;
[format ["S14 damaged past 0.4 it breaks off at once, even mid-pass (%1)", _s], _s isEqualTo ["RTB", "DAMAGED"]] call AIRT_fnc_check;
_s = ["LONGSHOT", 5, 8000, false, false, 0, 4, 401] call AIRT_fnc_step;
_s2 = ["MERGE", 10, 900, false, false, 0, 4, 401] call AIRT_fnc_step;
_s3 = ["MERGE", 31, 900, false, false, 0, 4, 401] call AIRT_fnc_step;
[format ["S15 out of time it goes home, after the pass it is in (%1, %2, %3)", _s, _s2, _s3],
    _s isEqualTo ["RTB", "TIME"] && { (_s2 select 0) == "MERGE" } && { _s3 isEqualTo ["RTB", "TIME"] }] call AIRT_fnc_check;
private _rulesOff = +_rules;
_rulesOff set [6, 0]; _rulesOff set [7, 0]; _rulesOff set [8, 0]; _rulesOff set [9, 0];
_s = ["INGRESS", 5, 12000, false, false, 999, 4, 9999, 0.9, true, _rulesOff] call AIRT_fnc_step;
[format ["S16 a rule switched off with a zero never fires (%1)", _s], _s isEqualTo ["INGRESS", ""]] call AIRT_fnc_check;

// ---------------------------------------------------------------------------------------------
// 8. the fight on real jets (fn_asfFight)
// ---------------------------------------------------------------------------------------------
private _savedFight = [A3U_asfFightTime, A3U_asfLoseTime, A3U_airJetLockBreakAlt, A3U_asfVisualRange, A3U_asfIRByTier];
// The target circles slowly so the fighter can close with it (flying straight it outruns the fighter).
AIRT_fnc_orbit = {
    params ["_target"];
    private _grpT = group (driver _target);
    while { waypoints _grpT isNotEqualTo [] } do { deleteWaypoint [_grpT, 0] };
    private _wp = _grpT addWaypoint [getPosATL _target, 0];
    _wp setWaypointType "LOITER"; _wp setWaypointLoiterRadius 2000; _wp setWaypointLoiterAltitude 1500; _wp setWaypointSpeed "LIMITED";
    _grpT setCurrentWaypoint _wp;
};
// Set the fighter up as the support routine does (patrol waypoint first, fire control), then start the fight.
AIRT_fnc_fight = {
    params ["_target", "_shooter", "_grpS", "_tier"];
    while { waypoints _grpS isNotEqualTo [] } do { deleteWaypoint [_grpS, 0] };
    private _wp = _grpS addWaypoint [getPosATL _shooter, 0];
    _wp setWaypointType "LOITER"; _wp setWaypointLoiterRadius 2000; _wp setWaypointLoiterAltitude 700;
    _grpS setCurrentWaypoint _wp;
    [_shooter, _tier] spawn A3A_fnc_asfFireControl;
    sleep 1;
    AIRT_outcome = "";
    AIRT_fightStart = time;
    [_shooter, _grpS, _target, getPosATL _target, 1e6, _tier] spawn { AIRT_outcome = _this call A3A_fnc_asfFight };
};
AIRT_fnc_state = { (_this getVariable ["A3U_asfState", "?"]) };
// the fight log with times since the fight began
AIRT_fnc_fightLog = { (_this getVariable ["A3U_asfFightLog", []]) apply { [(round (((_x select 0) - AIRT_fightStart) * 10)) / 10, _x select 1, _x select 2] } };
// state the fighter was in at _time (seconds since the fight began)
AIRT_fnc_stateAt = {
    params ["_log", "_time"];
    private _state = "";
    { if ((_x select 0) <= _time) then { _state = _x select 1 } } forEach _log;
    _state
};
AIRT_fnc_waitState = {
    params ["_shooter", "_states", "_secs"];
    private _deadline = time + _secs;
    waitUntil { sleep 0.25; ((_shooter call AIRT_fnc_state) in _states) || { AIRT_outcome != "" } || { time > _deadline } };
    (_shooter call AIRT_fnc_state) in _states
};

// --- 8a. a whole fight: long shot, merge, run out, come back, out of time -----------------------------
A3U_asfFightTime = [150, 150];
([false, false, 5000, "I_Plane_Fighter_04_F", false] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
[_target] call AIRT_fnc_orbit;
[_target, _shooter, _grpS, 6] call AIRT_fnc_fight;
sleep 2.5;
[format ["G01 the fight opens with the fighter attacking (state %1, combat mode %2)", _shooter call AIRT_fnc_state, combatMode _grpS],
    ((_shooter call AIRT_fnc_state) in ["INGRESS", "LONGSHOT"]) && { (_shooter getVariable ["A3U_asfTarget", objNull]) isEqualTo _target } && { combatMode _grpS == "RED" }] call AIRT_fnc_check;
private _trace = [];
private _extendOK = true;       // while it runs out: no target for the fire control, holding fire
private _extendSeen = false;
private _extendMax = 0;
private _backOK = false;        // attacking again after running out
private _deadline = time + 260;
private _nextTrace = 0;
waitUntil {
    sleep 0.5;
    private _st = _shooter call AIRT_fnc_state;
    if (_st == "EXTEND") then {
        if (_extendSeen && { !isNull (_shooter getVariable ["A3U_asfTarget", objNull]) || { combatMode _grpS != "BLUE" } }) then { _extendOK = false };
        _extendSeen = true;
        _extendMax = _extendMax max (_shooter distance _target);
    };
    if (_extendSeen && { _st in ["INGRESS", "LONGSHOT", "MERGE"] } && { (_shooter getVariable ["A3U_asfTarget", objNull]) isEqualTo _target } && { combatMode _grpS == "RED" }) then { _backOK = true };
    if (time >= _nextTrace) then {
        _nextTrace = time + 6;
        // [s, state, range, target off the fighter's nose, fighter km/h, fighter height, gun rounds are not counted here]
        _trace pushBack [round (time - AIRT_fightStart), _st, round (_shooter distance _target), round abs ((((_shooter getRelDir _target) + 180) mod 360) - 180), round speed _shooter, round ((getPosATL _shooter) select 2)];
    };
    AIRT_outcome != "" || { time > _deadline }
};
private _log = _shooter call AIRT_fnc_fightLog;
format ["fight trace [s, state, range, off nose, km/h, height]: %1", _trace] call AIRT_fnc_log;
format ["fight log [s, state, reason]: %1", _log] call AIRT_fnc_log;
private _shotsAt = (_shooter getVariable "AIRT_shots") apply { [(round (((_x select 2) - AIRT_fightStart) * 10)) / 10, [_x select 1] call A3A_fnc_airMissileSeeker, [_log, (_x select 2) - AIRT_fightStart] call AIRT_fnc_stateAt] };
format ["fight missiles [s, seeker, state it was fired in]: %1; furthest it ran out %2 m; outcome %3", _shotsAt, round _extendMax, AIRT_outcome] call AIRT_fnc_log;
private _states = _log apply { _x select 1 };
["G02 it went through the long shot and the merge", ("LONGSHOT" in _states) && { "MERGE" in _states }] call AIRT_fnc_check;
["G03 then it ran out, holding fire and with no missile target", _extendSeen && { _extendOK }] call AIRT_fnc_check;
[format ["G04 it ran out to at least 2.5 km (%1 m)", round _extendMax], _extendMax >= 2500] call AIRT_fnc_check;
["G05 and came back in to attack again", (_log findIf { (_x select 2) == "REENGAGE" }) >= 0 && { _backOK }] call AIRT_fnc_check;
["G06 no missile left the rail while it was running out or searching", (_shotsAt findIf { (_x select 2) in ["EXTEND", "SEARCH"] }) == -1] call AIRT_fnc_check;
[format ["G07 out of time or out of missiles it went home (%1 after %2 s), orders cleared", AIRT_outcome, round (time - AIRT_fightStart)],
    AIRT_outcome in ["TIME", "WINCHESTER"] && { isNull (_shooter getVariable ["A3U_asfTarget", objNull]) } && { count (waypoints _grpS) == 1 } && { alive _shooter }] call AIRT_fnc_check;
[format ["G08 going home it is careless and holds fire (%1, %2)", behaviour (driver _shooter), combatMode _grpS], combatMode _grpS == "BLUE" && { behaviour (driver _shooter) == "CARELESS" }] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 8b. hide from it: it searches, finds, searches again and gives up --------------------------------
A3U_asfFightTime = [900, 900]; A3U_asfLoseTime = [20, 20];
([false, false, 5000, "I_Plane_Fighter_04_F", false] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
[_target] call AIRT_fnc_orbit;
[_target, _shooter, _grpS, 6] call AIRT_fnc_fight;
sleep 5;
// "hidden": nothing counts as above the clutter or inside visual range (an AI target cannot be told to hide)
A3U_airJetLockBreakAlt = 100000; A3U_asfVisualRange = 0;
private _tHide = time;
private _ok = [_shooter, ["SEARCH"], 25] call AIRT_fnc_waitState;
[format ["H01 out of sight it starts searching after about 8 s (%1 s, state %2)", (round ((time - _tHide) * 10)) / 10, _shooter call AIRT_fnc_state], _ok && { (time - _tHide) >= 7 }] call AIRT_fnc_check;
sleep 1;
["H02 searching, it holds fire and has no missile target", isNull (_shooter getVariable ["A3U_asfTarget", objNull]) && { combatMode _grpS == "BLUE" }] call AIRT_fnc_check;
sleep 3;
A3U_airJetLockBreakAlt = 70; A3U_asfVisualRange = 1500;
_ok = [_shooter, ["INGRESS", "LONGSHOT", "MERGE"], 5] call AIRT_fnc_waitState;
sleep 0.5;
["H03 seen again, it attacks again", _ok && { (_shooter getVariable ["A3U_asfTarget", objNull]) isEqualTo _target } && { combatMode _grpS == "RED" }] call AIRT_fnc_check;
A3U_airJetLockBreakAlt = 100000; A3U_asfVisualRange = 0;
_tHide = time;
_deadline = time + 60;
_trace = [];
_nextTrace = 0;
waitUntil {
    sleep 0.5;
    if (time >= _nextTrace) then {
        _nextTrace = time + 5;
        _trace pushBack [round (time - _tHide), _shooter call AIRT_fnc_state, round (_shooter distance _target), round speed _shooter, round ((getPosATL _shooter) select 2)];
    };
    AIRT_outcome != "" || { time > _deadline }
};
format ["hide trace [s, state, range, km/h, height]: %1", _trace] call AIRT_fnc_log;
format ["hide log [s, state, reason]: %1", _shooter call AIRT_fnc_fightLog] call AIRT_fnc_log;
[format ["H04 hidden for 20 s, the fighter gives up: evaded (%1 after %2 s)", AIRT_outcome, (round ((time - _tHide) * 10)) / 10],
    AIRT_outcome == "EVADED" && { (time - _tHide) >= 19 } && { (time - _tHide) <= 30 } && { combatMode _grpS == "BLUE" }] call AIRT_fnc_check;
A3U_airJetLockBreakAlt = 70; A3U_asfVisualRange = 1500;
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 8c. hurt it and it breaks off; kill the target and the fight is won ------------------------------
([false, false, 5000, "I_Plane_Fighter_04_F", false] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
[_target] call AIRT_fnc_orbit;
[_target, _shooter, _grpS, 6] call AIRT_fnc_fight;
sleep 4;
_shooter setDamage 0.45;
_deadline = time + 6;
waitUntil { sleep 0.25; AIRT_outcome != "" || { time > _deadline } };
[format ["D10 damaged past 0.4 the fighter breaks off (%1)", AIRT_outcome], AIRT_outcome == "DAMAGED"] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

([false, false, 5000, "I_Plane_Fighter_04_F", false] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
[_target] call AIRT_fnc_orbit;
[_target, _shooter, _grpS, 6] call AIRT_fnc_fight;
sleep 4;
_target setDamage 1;
_deadline = time + 6;
waitUntil { sleep 0.25; AIRT_outcome != "" || { time > _deadline } };
[format ["D11 the aircraft goes down: the fight ends as a kill (%1)", AIRT_outcome], AIRT_outcome == "KILLED"] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 8d. out of missiles it goes home ------------------------------------------------------------------
A3U_asfIRByTier = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1];
([false, false, 1300, "I_Plane_Fighter_04_F", false] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
[_target, _shooter, _grpS, 1] call AIRT_fnc_fight;
_deadline = time + 70;
waitUntil { sleep 0.25; AIRT_outcome != "" || { time > _deadline } };
format ["winchester log [s, state, reason]: %1; missiles fired %2", _shooter call AIRT_fnc_fightLog, count (_shooter getVariable "AIRT_shots")] call AIRT_fnc_log;
[format ["W01 one heat seeker carried, one fired, and the fighter goes home (%1 after %2 s)", AIRT_outcome, round (time - AIRT_fightStart)],
    AIRT_outcome == "WINCHESTER" && { count (_shooter getVariable "AIRT_shots") == 1 }] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

// --- 8e. from 15 km: steered in (the engine loses a "destroy" target at that range), then the attack ----
([false, false, 5000, "I_Plane_Fighter_04_F", false] call AIRT_fnc_pair) params ["_target", "_shooter", "_grpT", "_grpS"];
_target allowDamage false;
_target setPosASL [14000, 19000, 1500];
[_target] call AIRT_fnc_orbit;
private _range0 = round (_shooter distance _target);
[_target, _shooter, _grpS, 6] call AIRT_fnc_fight;
sleep 2;
[format ["V01 at %1 m the fighter is steered in with a move waypoint, free to fire (%2, %3)", _range0, waypointType [_grpS, 1], combatMode _grpS],
    (waypointType [_grpS, 1]) == "MOVE" && { combatMode _grpS == "RED" } && { (_shooter getVariable ["A3U_asfTarget", objNull]) isEqualTo _target }] call AIRT_fnc_check;
_trace = [];
_nextTrace = 0;
_deadline = time + 90;
waitUntil {
    sleep 0.5;
    if (time >= _nextTrace) then {
        _nextTrace = time + 6;
        _trace pushBack [round (time - AIRT_fightStart), _shooter call AIRT_fnc_state, round (_shooter distance _target), round abs ((((_shooter getRelDir _target) + 180) mod 360) - 180), round speed _shooter, round ((getPosATL _shooter) select 2), waypointType [_grpS, 1]];
    };
    (waypointType [_grpS, 1]) == "DESTROY" || { AIRT_outcome != "" } || { time > _deadline }
};
format ["long ingress trace [s, state, range, off nose, km/h, height, waypoint]: %1", _trace] call AIRT_fnc_log;
format ["long ingress log [s, state, reason]: %1", _shooter call AIRT_fnc_fightLog] call AIRT_fnc_log;
[format ["V02 it closed to 6 km and went over to the attack (%1 m after %2 s, waypoint %3)", round (_shooter distance _target), round (time - AIRT_fightStart), waypointType [_grpS, 1]],
    (waypointType [_grpS, 1]) == "DESTROY" && { (_shooter distance _target) < 6500 }] call AIRT_fnc_check;
["V03 on the way in it reached the long-shot state", "LONGSHOT" in ((_shooter call AIRT_fnc_fightLog) apply { _x select 1 })] call AIRT_fnc_check;
{ deleteVehicleCrew _x; deleteVehicle _x } forEach [_shooter];
_deadline = time + 5;
waitUntil { sleep 0.25; AIRT_outcome != "" || { time > _deadline } };
[format ["V04 the fighter is gone mid-fight: the fight ends as lost (%1)", AIRT_outcome], AIRT_outcome == "LOST"] call AIRT_fnc_check;
[_target, _shooter] call AIRT_fnc_cleanup;

A3U_asfFightTime = _savedFight select 0; A3U_asfLoseTime = _savedFight select 1; A3U_airJetLockBreakAlt = _savedFight select 2;
A3U_asfVisualRange = _savedFight select 3; A3U_asfIRByTier = _savedFight select 4;

A3U_missileDefence_enabled = _saved select 0; A3U_airFlareDecoyChance = _saved select 1; A3U_airJetLockBreakAlt = _saved select 2;
format ["DONE pass=%1 fail=%2", AIRT_pass, AIRT_fail] call AIRT_fnc_log;
