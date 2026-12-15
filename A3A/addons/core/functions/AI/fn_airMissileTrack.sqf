/*
Author: Antistasi Ultimate
    Follows one missile fired at a friendly aircraft for its whole flight and decides, tick by tick,
    whether the pilot has beaten it (rules: A3A_fnc_airMissileEval). While it is a threat the crew get a
    running warning (direction, time to impact, what to do, progress); when it is beaten it is turned
    away from the aircraft (A3A_fnc_airMissileSteer, on the machine that owns the missile) and the crew
    are told what worked.

    Replaces the old "flares = dice roll" defence for player pilots. AI-flown friendly aircraft cannot
    fly the geometry, so they keep that roll (set by A3A_fnc_airCMDeployed as A3U_cmAutoDefeat).

    Started only by A3A_fnc_airMissileIncoming, which guarantees one tracker per missile.

Arguments:
    0: <OBJECT> The aircraft being shot at
    1: <OBJECT> The missile
    2: <STRING> Its ammo class
    3: <OBJECT> The vehicle that fired it (may be null)

Return Value:
    <NIL>

Scope: Server
Environment: Scheduled (must be spawned)
Public: No
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_veh", "_missile", "_ammo", ["_shooter", objNull]];

private _seeker = [_ammo] call A3A_fnc_airMissileSeeker;
private _airLaunched = !isNull _shooter && { _shooter isKindOf "Plane" };
private _cfg = call A3A_fnc_airMissileCfg;
private _tick = missionNamespace getVariable ["A3U_missileTick", 0.1];
private _hudInterval = missionNamespace getVariable ["A3U_missileHUD_interval", 0.5];
private _autoRadius = missionNamespace getVariable ["A3U_decoyScanRadius", 1500];
private _deflect = missionNamespace getVariable ["A3U_missileDeflectAngle", 10];
private _turnRate = missionNamespace getVariable ["A3U_missileTurnRate", 60];
Debug_4("Tracking %1 (%2 seeker) fired by %3 at %4",_ammo,_seeker,typeOf _shooter,typeOf _veh);

// Total damage across the airframe and every hit point, to tell a hit from a miss afterwards.
private _fnc_hurt = {
    private _sum = damage _veh;
    { _sum = _sum + _x } forEach ((getAllHitPointsDamage _veh) param [2, []]);
    _sum
};
// The direction a beaten missile is turned onto: _base swung _deg degrees towards _hint.
private _fnc_deflect = {
    params ["_base", "_hint", "_deg"];
    private _perp = _hint vectorDiff (_base vectorMultiply (_hint vectorDotProduct _base));
    if (vectorMagnitude _perp < 0.01) then { _perp = [0, 0, -1] vectorDiff (_base vectorMultiply (-(_base select 2))) };
    if (vectorMagnitude _perp < 0.01) then { _perp = [1, 0, 0] };
    vectorNormalized (_base vectorAdd ((vectorNormalized _perp) vectorMultiply (tan _deg)))
};

private _state = [0, 0, 0, 0];
private _start = time;
private _last = time;
private _hurt0 = call _fnc_hurt;
private _reason = "";
private _nextHud = 0;
private _dist = 0;
private _agl = 0;
private _mPos = getPosASL _missile;
private _mVel = velocity _missile;
private _vPos = getPosASL _veh;
private _vVel = velocity _veh;

while { alive _veh && { alive _missile } } do {
    private _now = time;
    private _dt = _now - _last;
    _last = _now;
    _mPos = getPosASL _missile;
    _mVel = velocity _missile;
    _vPos = getPosASL _veh;
    _vVel = velocity _veh;
    _agl = (_vPos select 2) - ((getTerrainHeightASL _vPos) max 0);     // above the ground, or the sea (ATL would measure from the sea bed)

    private _result = [
        _seeker, _airLaunched, _mPos, _mVel, _vPos, _vVel, _agl,
        terrainIntersectASL [_mPos, _vPos],
        _now - (_veh getVariable ["A3U_cmTime", -1e6]),
        _now - _start, _dt, _state, _cfg
    ] call A3A_fnc_airMissileEval;
    _result params ["_r", "_progress", "_advice", "_d", "_tti"];
    _dist = _d;

    // AI pilot whose countermeasures won the legacy roll
    if (_r == "" && { _now < (_veh getVariable ["A3U_cmAutoDefeat", 0]) } && { _dist <= _autoRadius }) then { _r = "FLARE" };
    if (_r != "") exitWith { _reason = _r };

    if (_now >= _nextHud) then {
        _nextHud = _now + _hudInterval;
        private _players = (crew _veh) select { isPlayer _x };
        if (_players isNotEqualTo []) then {
            // With several missiles in the air only the nearest one drives the display.
            (_veh getVariable ["A3U_missilePrimary", [objNull, 0, -1]]) params ["_pMissile", "_pDist", "_pTime"];
            if (_pMissile isEqualTo _missile || { isNull _pMissile } || { _now - _pTime > 1.5 } || { _dist < _pDist }) then {
                _veh setVariable ["A3U_missilePrimary", [_missile, _dist, _now]];
                private _clock = round ((_veh getRelDir _missile) / 30);
                if (_clock == 0) then { _clock = 12 };
                private _rise = ((_mPos select 2) - (_vPos select 2)) / (_dist max 1);
                private _elev = 0;
                if (_rise > 0.26) then { _elev = 1 };
                if (_rise < -0.26) then { _elev = -1 };
                private _others = ({ alive _x } count (_veh getVariable ["A3U_trackedMissiles", []])) - 1;
                ["TRACK", _seeker, _clock, _elev, _tti, _progress, _advice, _others max 0] remoteExecCall ["A3A_fnc_airThreatHUD", _players];
            };
        };
    };

    sleep _tick;
};

private _players = [];
if (alive _veh) then { _players = (crew _veh) select { isPlayer _x } };

if (_reason != "") then {
    Debug_3("%1 defeated (%2) at %3 m",_ammo,_reason,round _dist);
    // Where the beaten missile is sent: a fixed direction, at least _deflect degrees off the aircraft.
    private _mDir = vectorNormalized _mVel;
    private _vDir = vectorNormalized _vVel;
    private _losDir = vectorNormalized (_vPos vectorDiff _mPos);
    private _aimDir = switch (_reason) do {
        case "BEAM";
        case "FLARE": {
            // towards the countermeasure cloud, behind and below the aircraft
            [_losDir, (_vDir vectorMultiply -60) vectorAdd [0, 0, -40], _deflect] call _fnc_deflect
        };
        case "DECK": {
            // into the ground behind the aircraft
            [_losDir, (_vDir vectorMultiply -80) vectorAdd [0, 0, -(_agl + 5)], _deflect] call _fnc_deflect
        };
        default {
            // masked, out of energy or already past: straight on and nose-down
            [_mDir, [0, 0, -1], _deflect] call _fnc_deflect
        };
    };

    if (_players isNotEqualTo []) then { ["END", _reason] remoteExecCall ["A3A_fnc_airThreatHUD", _players] };

    if (local _missile) then {
        [_missile, _aimDir, _turnRate] spawn A3A_fnc_airMissileSteer;
    } else {
        [_missile, _aimDir, _turnRate] remoteExec ["A3A_fnc_airMissileSteer", _missile];
    };
    // Stay registered until it is gone, so the sweep does not pick the same missile up again.
    private _until = time + 60;
    waitUntil { sleep 0.5; !alive _missile || { time > _until } };
} else {
    // The missile is gone without being beaten: it either hit or flew past on its own.
    if (alive _veh && { _players isNotEqualTo [] }) then {
        sleep 0.5;
        if (alive _veh) then {
            ["END", ["MISSED", "HIT"] select ((call _fnc_hurt) > _hurt0 + 0.01)] remoteExecCall ["A3A_fnc_airThreatHUD", _players];
        };
    };
};

if (!isNull _veh) then {
    _veh setVariable ["A3U_trackedMissiles", (_veh getVariable ["A3U_trackedMissiles", []]) select { alive _x && { _x isNotEqualTo _missile } }];
};
