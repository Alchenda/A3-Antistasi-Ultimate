#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    The leader's situation assessment: everything the tactical brain needs to pick a tactic, built
    from what the group actually KNOWS. Enemy positions are the engine's believed positions
    (targetKnowledge), never the true ones, and only targets the group itself knows are counted.

    Returned keys:
        pos, role, home, homeDist, leash          own position and tether
        enemies       <ARRAY> of [dist, index, kind, object, believedPos, age], nearest first.
                      kind is "INF", "VEH", "STATIC", "ARMOR" or "AIR"
        enemyCount    <NUMBER>
        nearest       <OBJECT> nearest known ground enemy (objNull if none)
        dist          <NUMBER> distance to threatPos
        threatPos     <ARRAY>  believed position of the nearest threat. With no known enemy this is
                      the reported position (reinforcing), a point along the bearing fire came from
                      (unknown), or the last known position
        threatHomeDist <NUMBER> distance of threatPos from home
        lastKnown     <ARRAY>  last believed enemy position, [] if never in contact
        armor, armorDist, air, airDist            armed armour / aircraft the group knows of
        enemyStrength, friendStrength, ratio      weighted force balance (ratio > 1 = we are stronger)
        strength, moveCount                       own fighting head count / size of the maneuver element
        losses        <NUMBER> 0..1 share of the group lost since the brain first ran
        conf          <NUMBER> 0..1 group confidence (A3A_fnc_groupConfidence)
        visible       <BOOL>   an enemy was seen within the last few seconds
        enemyInBuilding <BOOL>
        underFire     <BOOL>   rounds landing near or a man hit within the last seconds
        initiative    <BOOL>   we know of them and nothing suggests they have engaged us yet
        unknown       <BOOL>   being shot at by somebody we cannot place
        reinforcing   <BOOL>   answering a radioed contact report (reinforcePos: where to)
        haveAT, haveMG, haveNVG <BOOL>, radio <NUMBER> 0 none / 1 personal / 2 manpack
        night         <BOOL>
        buildingsNear <NUMBER> enterable buildings close to the leader
        vehicleMode   <BOOL>   the leader is mounted

Arguments:
    0: <GROUP>

Return Value:
    <HASHMAP>

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: private _sit = [_group] call A3A_fnc_tacAssess;
*/

params ["_group"];

private _leader = leader _group;
private _lpos = getPosATL _leader;
private _traits = [_group] call A3A_fnc_tacTraits;
private _now = time;

private _range = missionNamespace getVariable ["A3U_brain_range", 600];
private _maxAge = missionNamespace getVariable ["PATCOM_TARGET_TIME", 120];

// ---------------------------------------------------------------------------------------------
// Known enemies
// ---------------------------------------------------------------------------------------------
private _enemies = [];
private _armor = objNull;
private _armorDist = 1e6;
private _air = objNull;
private _airDist = 1e6;
private _enemyStrength = 0;
private _freshest = 1e6;

{
    private _t = _x;
    if (!alive _t) then {continue};
    private _tk = _leader targetKnowledge _t;
    if !(_tk select 0) then {continue};

    private _p = _tk select 6;
    private _bel = [_p select 0, _p select 1, 0];
    private _d = _lpos distance2D _bel;
    private _age = _now - (_tk select 2);
    private _kind = "INF";
    private _w = 1;

    if (_t isKindOf "CAManBase") then {
        if !([_t] call A3A_fnc_canFight) then {_kind = ""};
    } else {
        if (((crew _t) findIf {alive _x}) == -1) then {
            _kind = "";                                     // abandoned or dead vehicle
        } else {
            _kind = "VEH";
            _w = 2;
            if (_t isKindOf "StaticWeapon") then {_kind = "STATIC"};
            if (_t isKindOf "Air") then {
                _kind = "AIR";
                _w = 0;
                if (canFire _t && {count (weapons _t) > 1}) then {
                    _w = 4;
                    if (_d < _airDist) then {_air = _t; _airDist = _d};
                };
            };
            if (_t isKindOf "Tank" || {_t isKindOf "Wheeled_APC_F"}) then {
                _kind = "ARMOR";
                _w = 3;
                if (canFire _t) then {
                    _w = 8;
                    if (_d < _armorDist) then {_armor = _t; _armorDist = _d};
                };
            };
        };
    };
    if (_kind isEqualTo "") then {continue};

    _enemyStrength = _enemyStrength + _w;
    if (_age < _freshest) then {_freshest = _age};
    // the running index keeps the sort from ever having to compare two objects
    _enemies pushBack [_d, count _enemies, _kind, _t, _bel, _age];
} forEach (_leader targets [true, _range, [], _maxAge]);

_enemies sort true;
private _count = count _enemies;

private _nearest = objNull;
private _dist = 1e6;
private _threatPos = [];
if (_count > 0) then {
    private _ground = _enemies select {(_x select 2) isNotEqualTo "AIR"};
    private _e = if (_ground isEqualTo []) then {_enemies select 0} else {_ground select 0};
    if (_ground isNotEqualTo []) then {_nearest = _e select 3};
    _dist = _e select 0;
    _threatPos = +(_e select 4);
    _group setVariable ["A3A_tacLastKnown", [_threatPos, _now]];
};

// ---------------------------------------------------------------------------------------------
// Pressure
// ---------------------------------------------------------------------------------------------
private _alive = (units _group) select {alive _x};
private _underFire = ((_alive findIf {(_now - (_x getVariable ["A3A_suppStamp", -1e6])) < 15}) != -1)
    || {(_now - (_group getVariable ["A3A_tacLastHit", -1e6])) < 20};
if (_underFire) then {_group setVariable ["A3A_tacCompromised", true]};

// ---------------------------------------------------------------------------------------------
// Contact report being answered (A3A_fnc_tacRadioReceive). It stays in force while the enemy is
// only known from the report; it ends when it expires or the fight finds the group.
// ---------------------------------------------------------------------------------------------
private _reinforcing = false;
private _reinforcePos = [];
private _rf = _group getVariable ["A3A_tacReinforce", []];
if (_rf isNotEqualTo []) then {
    if (_underFire || {_now >= (_rf select 1)}) then {
        _group setVariable ["A3A_tacReinforce", nil];
    } else {
        _reinforcing = true;
        _reinforcePos = +(_rf select 0);
    };
};

// ---------------------------------------------------------------------------------------------
// No known enemy: reported contact, unseen shooter, or last known position
// ---------------------------------------------------------------------------------------------
private _unknown = false;
private _lk = _group getVariable ["A3A_tacLastKnown", []];
private _lastKnown = if (_lk isEqualTo []) then {[]} else {_lk select 0};

if (_count == 0) then {
    private _hint = _group getVariable ["A3A_tacHint", []];
    call {
        if (_reinforcing) exitWith {_threatPos = +_reinforcePos};
        if (_hint isNotEqualTo [] && {(_now - (_hint select 1)) < (missionNamespace getVariable ["A3U_brain_unknownTimeout", 40])}) exitWith {
            _unknown = true;
            private _h = _lpos getPos [150, _hint select 0];
            _threatPos = [_h select 0, _h select 1, 0];
        };
        if (_lastKnown isNotEqualTo []) exitWith {_threatPos = +_lastKnown};
        private _f = _lpos getPos [100, getDir _leader];
        _threatPos = [_f select 0, _f select 1, 0];
    };
    _dist = _lpos distance2D _threatPos;
};

// ---------------------------------------------------------------------------------------------
// Own force
// ---------------------------------------------------------------------------------------------
([_group] call A3A_fnc_tacUnits) params ["_fighters", "_fixed", "_fire", "_move"];
private _strength = (count _fighters) + (count _fixed);

private _friendCache = _group getVariable ["A3A_tacFriendCache", [0, -1e6]];
if ((_now - (_friendCache select 1)) > 10) then {
    private _n = count (((units (side _group)) inAreaArray [_lpos, 120, 120]) select {alive _x && {(group _x) isNotEqualTo _group}});
    _friendCache = [_n, _now];
    _group setVariable ["A3A_tacFriendCache", _friendCache];
};
private _friendStrength = _strength + 0.5 * (_friendCache select 0);
private _ratio = _friendStrength / (_enemyStrength max 0.5);

private _losses = (1 - ((count _alive) / (_traits get "strength0"))) max 0;

// Equipment does not change often: refresh every 20 s.
private _assets = _group getVariable ["A3A_tacAssets", []];
if (_assets isEqualTo [] || {(_now - (_assets select 0)) > 20}) then {
    private _at = false;
    private _mg = false;
    private _nvg = true;
    private _radio = 0;
    private _haveTypes = !isNil "allMachineGuns";
    private _radiomen = if (isNil "A3A_faction_all") then {[]} else {A3A_faction_all getOrDefault ["Radiomen", []]};
    private _radioPacks = missionNamespace getVariable ["allBackpacksRadio", []];
    private _dummyNVG = missionNamespace getVariable ["dummyNVGs", []];
    {
        private _type = if (_haveTypes) then {_x call A3A_fnc_typeOfSoldier} else {"Normal"};
        // What his launcher can engage is read from its ammunition, not from the soldier type:
        // typeOfSoldier files every lock-on launcher (the common light AT ones included) under AAMan.
        private _launcher = secondaryWeapon _x;
        private _canAT = false;
        private _canAA = false;
        if (_launcher isNotEqualTo "") then {
            private _fits = (compatibleMagazines _launcher) apply {toLowerANSI _x};
            private _rounds = (secondaryWeaponMagazine _x) + ((magazines _x) select {(toLowerANSI _x) in _fits});
            if (_rounds isNotEqualTo []) then {
                private _ammo = getText (configFile >> "CfgMagazines" >> (_rounds select 0) >> "ammo");
                private _airLock = getNumber (configFile >> "CfgAmmo" >> _ammo >> "airLock");
                _canAT = _airLock < 2;          // 2 = anti-air only
                _canAA = _airLock > 0;
            };
        };
        _x setVariable ["A3A_tacLauncher", [_canAT, _canAA]];
        if (_canAT) then {_at = true};
        if (_type in ["MGMan", "StaticGunner"]) then {_mg = true};
        private _hmd = hmd _x;
        if (_hmd isEqualTo "" || {_hmd in _dummyNVG}) then {_nvg = false};
        if ((backpack _x) in _radioPacks || {(_x getVariable ["unitType", ""]) in _radiomen}) then {
            _radio = 2;
        } else {
            if (_radio < 1 && {(_x getSlotItemName 611) isNotEqualTo ""}) then {_radio = 1};
        };
    } forEach (_fighters + _fixed);
    _assets = [_now, _at, _mg, _nvg, _radio];
    _group setVariable ["A3A_tacAssets", _assets];
};

// ---------------------------------------------------------------------------------------------
// Initiative
// ---------------------------------------------------------------------------------------------
private _initiative = _count > 0
    && {!_underFire}
    && {!(_group getVariable ["A3A_tacCompromised", false])}
    && {(_now - (_group getVariable ["A3A_tacContactStart", _now])) < (missionNamespace getVariable ["A3U_brain_ambushWindow", 45])};

private _inBuilding = !isNull _nearest
    && {_nearest isKindOf "CAManBase"}
    && {[getPosASL _nearest] call A3A_fnc_isBuildingPosition};

private _bldCache = _group getVariable ["A3A_tacBldCache", [0, -1e6]];
if ((_now - (_bldCache select 1)) > 15) then {
    _bldCache = [count ((nearestObjects [_lpos, ["House"], 50, true]) select {(_x buildingPos -1) isNotEqualTo []}), _now];
    _group setVariable ["A3A_tacBldCache", _bldCache];
};

private _home = _traits get "home";

createHashMapFromArray [
    ["pos", _lpos],
    ["role", _traits get "role"],
    ["home", _home],
    ["homeDist", _lpos distance2D _home],
    ["leash", _traits get "leash"],
    ["enemies", _enemies],
    ["enemyCount", _count],
    ["nearest", _nearest],
    ["dist", _dist],
    ["threatPos", _threatPos],
    ["threatHomeDist", _threatPos distance2D _home],
    ["lastKnown", _lastKnown],
    ["armor", _armor],
    ["armorDist", _armorDist],
    ["air", _air],
    ["airDist", _airDist],
    ["enemyStrength", _enemyStrength],
    ["friendStrength", _friendStrength],
    ["ratio", _ratio],
    ["strength", _strength],
    ["moveCount", count _move],
    ["losses", _losses],
    ["conf", [_group] call A3A_fnc_groupConfidence],
    ["visible", _freshest < 8],
    ["enemyInBuilding", _inBuilding],
    ["underFire", _underFire],
    ["initiative", _initiative],
    ["unknown", _unknown],
    ["reinforcing", _reinforcing],
    ["reinforcePos", _reinforcePos],
    ["haveAT", _assets select 1],
    ["haveMG", _assets select 2],
    ["haveNVG", _assets select 3],
    ["radio", _assets select 4],
    ["night", sunOrMoon < 1],
    ["buildingsNear", _bldCache select 0],
    ["vehicleMode", !isNull objectParent _leader]
]
