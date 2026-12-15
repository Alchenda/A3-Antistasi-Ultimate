/*
Author: Antistasi Ultimate
    Weapons discipline for an enemy air superiority fighter (fn_SUP_ASFRoutine). The engine AI flies the
    aircraft and uses the gun as it likes; this decides when it may use a missile, so a fight is not
    settled by a salvo from beyond visual range.

    - Loadout by war tier: the fighter keeps only A3U_asfRadarByTier / A3U_asfIRByTier missiles.
    - Every air-to-air missile is held (its pylon is emptied). A shot is one round handed back and fired
      at once. Measured on a dedicated server: the AI never fires a held missile, and a round handed back
      with fireAtTarget leaves within half a second, guided - but only from the pylon the launcher is
      loaded from (the first one carrying that weapon). A round put on any other pylon never leaves. So
      every shot of a kind goes through the same pylon; if a shot fails to leave, the next pylon is tried.
    - Radar shot: only at a jet (never a helicopter or a slow propeller aircraft), only between
      A3U_asfRadarMinRange and A3U_asfRadarMaxRange, and only after a lock has been built
      (A3A_fnc_asfLockStep): clear line of sight, target in front of the fighter, target above the ground
      clutter. The hunted crew watch the lock build and can break it.
    - Heat seeker: inside A3U_asfIRMaxRange with the target in front of the fighter for A3U_asfIRTime.
    - One missile in the air at a time, and A3U_asfShotGap seconds between launches.

    The target is the plane variable A3U_asfTarget, set by the fight (A3A_fnc_asfFight) while the fighter
    is attacking and cleared while it runs out or searches. Aircraft whose missiles
    are not on pylons are left to the engine. Pylons with no rounds show no missile, so a fighter carries
    visibly less than its full load.

    Tunables: fn_initVarUltimate.sqf (A3U_asf*). A3U_asfFireControl_enabled = false leaves the engine in charge.
    State for tests and debugging (plane variables, this machine only): A3U_asfRadarLeft, A3U_asfIRLeft,
    A3U_asfLock, A3U_asfShots.

Arguments:
    0: <OBJECT> The fighter, crewed, loadout already applied
    1: <SCALAR> War tier 1..10 to equip for (default: the campaign's current tier)

Return Value:
    <NIL>

Scope: Machine that owns the fighter (the server, for supports)
Environment: Scheduled (must be spawned)
Public: No

Example:
    [_plane] spawn A3A_fnc_asfFireControl;
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params [["_plane", objNull, [objNull]], ["_tier", -1, [0]]];

if !(missionNamespace getVariable ["A3U_asfFireControl_enabled", true]) exitWith {};
if (!alive _plane || { !local _plane }) exitWith {};
if (_tier < 0) then { _tier = missionNamespace getVariable ["tierWar", 1] };
_tier = ((round _tier) max 1) min 10;

// Missiles allowed at this tier; -1 = whatever the loadout carries.
private _allow = createHashMapFromArray [
    ["RADAR", (missionNamespace getVariable ["A3U_asfRadarByTier", [0, 0, 0, 1, 1, 2, 2, 3, 4, -1]]) param [_tier - 1, -1]],
    ["IR", (missionNamespace getVariable ["A3U_asfIRByTier", [2, 2, 2, 2, 3, 3, 4, 4, -1, -1]]) param [_tier - 1, -1]]
];

// seeker -> [rounds left, [[pylon index, weapon], ...], which of those pylons shots go through].
// Every air-to-air pylon is emptied here; rounds over the tier's allowance are simply never handed back.
private _pools = createHashMapFromArray [["RADAR", [0, [], 0]], ["IR", [0, [], 0]]];
{
    if (_x != "") then {
        private _index = _forEachIndex + 1;
        private _ammo = getText (configFile >> "CfgMagazines" >> _x >> "ammo");
        if (getNumber (configFile >> "CfgAmmo" >> _ammo >> "airLock") > 0 && { _ammo isKindOf ["MissileBase", configFile >> "CfgAmmo"] }) then {
            private _seeker = [_ammo] call A3A_fnc_airMissileSeeker;
            if (_seeker in _pools) then {
                private _rounds = _plane ammoOnPylon _index;
                if !(_rounds isEqualType 0) then { _rounds = 0 };
                _plane setAmmoOnPylon [_index, 0];
                private _budget = _allow get _seeker;
                private _keep = _rounds;
                if (_budget >= 0) then {
                    _keep = _rounds min _budget;
                    _allow set [_seeker, _budget - _keep];
                };
                private _pool = _pools get _seeker;
                _pool set [0, (_pool select 0) + _keep];
                (_pool select 1) pushBack [_index, getText (configFile >> "CfgMagazines" >> _x >> "pylonWeapon")];
            };
        };
    };
} forEach (getPylonMagazines _plane);

private _fnc_left = { (_pools get _this) select 0 };
private _fnc_publish = {
    _plane setVariable ["A3U_asfRadarLeft", "RADAR" call _fnc_left];
    _plane setVariable ["A3U_asfIRLeft", "IR" call _fnc_left];
};
call _fnc_publish;
Debug_4("Fire control for %1 at tier %2: %3 radar and %4 heat-seeking missiles",typeOf _plane,_tier,"RADAR" call _fnc_left,"IR" call _fnc_left);
if (("RADAR" call _fnc_left) + ("IR" call _fnc_left) == 0) exitWith {};

_plane setVariable ["A3U_asfShots", 0];
_plane addEventHandler ["Fired", {
    params ["_plane", "", "", "", "", "", "_projectile"];
    if (_projectile isKindOf "MissileBase") then {
        _plane setVariable ["A3U_asfShots", (_plane getVariable ["A3U_asfShots", 0]) + 1];
        _plane setVariable ["A3U_asfMissile", _projectile];
        _plane setVariable ["A3U_asfShotTime", time];
    };
}];

private _tick = missionNamespace getVariable ["A3U_asfTick", 0.5];
private _shotGap = missionNamespace getVariable ["A3U_asfShotGap", 15];
private _releaseTimeout = missionNamespace getVariable ["A3U_asfReleaseTimeout", 3];
private _radarMin = missionNamespace getVariable ["A3U_asfRadarMinRange", 2000];
private _radarMax = missionNamespace getVariable ["A3U_asfRadarMaxRange", 10000];
private _radarCone = missionNamespace getVariable ["A3U_asfRadarCone", 50];
private _radarMinSpeed = missionNamespace getVariable ["A3U_asfRadarMinTargetSpeed", 450];
private _lockTime = missionNamespace getVariable ["A3U_asfLockTime", 6];
private _lossTime = missionNamespace getVariable ["A3U_asfLockLossTime", 2];
private _altMin = missionNamespace getVariable ["A3U_airJetLockBreakAlt", 70];
private _altFull = missionNamespace getVariable ["A3U_asfLockAltFull", 300];
private _irMin = missionNamespace getVariable ["A3U_asfIRMinRange", 300];
private _irMax = missionNamespace getVariable ["A3U_asfIRMaxRange", 3000];
private _irCone = missionNamespace getVariable ["A3U_asfIRCone", 40];
private _irTime = missionNamespace getVariable ["A3U_asfIRTime", 2];

private _target = objNull;
private _pending = [];          // [pool, pylon index, give-up time, shot count before]
// Hands one round back and fires it. If it never leaves it is taken back (see the loop).
private _fnc_release = {
    params ["_seeker"];
    private _pool = _pools get _seeker;
    _pool params ["_left", "_pylons", "_use"];
    if (_left <= 0 || { _pylons isEqualTo [] }) exitWith { false };
    (_pylons select _use) params ["_index", "_weapon"];
    _pool set [0, _left - 1];
    _plane setAmmoOnPylon [_index, 1];
    _plane fireAtTarget [_target, _weapon];
    _pending = [_pool, _index, time + _releaseTimeout, _plane getVariable ["A3U_asfShots", 0]];
    true
};

private _lock = 0;
private _irT = 0;
private _wasLocking = false;
private _last = time;
while { alive _plane && { local _plane } && { canFire _plane } && { _pending isNotEqualTo [] || { ("RADAR" call _fnc_left) + ("IR" call _fnc_left) > 0 } } } do {
    sleep _tick;
    private _now = time;
    private _dt = _now - _last;
    _last = _now;

    // A shot is on its way off the rail: wait for it, or take the round back if it never leaves.
    if (_pending isNotEqualTo []) then {
        _pending params ["_pool", "_index", "_giveUp", "_shotsBefore"];
        if ((_plane getVariable ["A3U_asfShots", 0]) > _shotsBefore) then {
            _pending = [];
            call _fnc_publish;
        } else {
            if (_now > _giveUp) then {
                // Not the pylon this launcher fires from: take the round back, use the next one from now on.
                _plane setAmmoOnPylon [_index, 0];
                _pool set [0, (_pool select 0) + 1];
                _pool set [2, ((_pool select 2) + 1) mod (count (_pool select 1))];
                _pending = [];
            };
        };
        continue;
    };

    _target = _plane getVariable ["A3U_asfTarget", objNull];
    private _locking = false;
    private _fired = false;
    private _radarShot = false;
    private _free = alive _target
        && { _target isKindOf "Air" }
        && { !alive (_plane getVariable ["A3U_asfMissile", objNull]) }
        && { _now - (_plane getVariable ["A3U_asfShotTime", -1e6]) >= _shotGap };

    if (_free) then {
        private _dist = _plane distance _target;
        private _offNose = abs ((((_plane getRelDir _target) + 180) mod 360) - 180);
        private _blocked = terrainIntersectASL [getPosASL _plane, getPosASL _target];

        _radarShot = ("RADAR" call _fnc_left) > 0
            && { _dist >= _radarMin } && { _dist <= _radarMax }
            && { !(_target isKindOf "Helicopter") }
            && { getNumber (configOf _target >> "maxSpeed") >= _radarMinSpeed };

        if (_radarShot) then {
            _irT = 0;
            _lock = [_lock, _dt, _blocked, _offNose, ((getPosASL _target) select 2) - ((getTerrainHeightASL (getPosASL _target)) max 0), _radarCone, _altMin, _altFull, _lockTime, _lossTime] call A3A_fnc_asfLockStep;
            if (_lock >= 1) then {
                _lock = 0;
                _fired = ["RADAR"] call _fnc_release;
            } else {
                _locking = _lock > 0;
            };
        } else {
            _lock = 0;
            if (("IR" call _fnc_left) > 0 && { _dist >= _irMin } && { _dist <= _irMax } && { !_blocked } && { _offNose <= _irCone }) then {
                _irT = _irT + _dt;
                if (_irT >= _irTime) then {
                    _irT = 0;
                    _fired = ["IR"] call _fnc_release;
                };
            } else {
                _irT = 0;
            };
        };
    } else {
        _lock = 0;
        _irT = 0;
    };
    _plane setVariable ["A3U_asfLock", _lock];

    // The hunted crew watch the lock build, and are told when they have broken it (not when it lapsed
    // because the fight closed inside radar range or a missile went out).
    if (_locking || { _wasLocking && { _radarShot } && { !_fired } }) then {
        private _players = [];
        if (alive _target) then { _players = (crew _target) select { isPlayer _x } };
        if (_players isNotEqualTo []) then {
            if (_locking) then {
                private _clock = round ((_target getRelDir _plane) / 30);
                if (_clock == 0) then { _clock = 12 };
                private _rise = (((getPosASL _plane) select 2) - ((getPosASL _target) select 2)) / ((_plane distance _target) max 1);
                private _elev = 0;
                if (_rise > 0.26) then { _elev = 1 };
                if (_rise < -0.26) then { _elev = -1 };
                ["LOCK", _clock, _elev, _lock, _altMin] remoteExecCall ["A3A_fnc_airThreatHUD", _players];
            } else {
                ["END", "UNLOCK"] remoteExecCall ["A3A_fnc_airThreatHUD", _players];
            };
        };
    };
    _wasLocking = _locking;
};

_plane setVariable ["A3U_asfLock", 0];
