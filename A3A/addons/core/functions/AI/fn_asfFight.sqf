/*
Author: Antistasi Ultimate
    One fight between an enemy air superiority fighter and the aircraft it was sent after
    (fn_SUP_ASFRoutine). The engine AI still flies and shoots; this decides what it is trying to do,
    so the fight has phases a pilot can read and use:

      INGRESS / LONGSHOT / MERGE   it attacks: comes in, builds its radar lock, then the close fight
      EXTEND   after a pass it runs straight out, weapons held, before turning back in
      SEARCH   it has lost sight of the aircraft: it flies to where the aircraft was heading and orbits
      RTB      it gives up: lost for too long, out of missiles, damaged or out of time

    The decisions are A3A_fnc_asfFightStep and A3A_fnc_asfContactStep; this function gathers the facts
    for them and turns each new state into orders. Measured on a dedicated server: an AI jet in combat
    ignores a move waypoint, so EXTEND and SEARCH put the group in careless / hold fire, and going back
    to combat / fire at will with a "destroy" waypoint brings it round on the target in about 12 s.
    The engine forgets nothing at close range (forgetTarget lasts under 3 s), so while the fighter is
    "blind" it is the hold-fire order and the missile hold (A3U_asfTarget cleared) that keep it from
    shooting. Beyond about 12 km the opposite happens: the engine loses the aircraft seconds after it is
    revealed, ticks the "destroy" waypoint off and flies on. So from long range the fighter is steered
    in with a move waypoint kept on the aircraft (A3U_asfVectorRange), and only attacks once closer.

    The hunted crew are told when it runs out and when it loses them; every rebel is told when it
    goes home.

    Tunables: fn_initVarUltimate.sqf (A3U_asfFight*, A3U_asfMerge*, A3U_asfExtend*, A3U_asfLoseTime ...).
    State for tests and debugging (plane variables): A3U_asfState, A3U_asfFightLog [[time, state, reason], ...].

Arguments:
    0: <OBJECT> The fighter
    1: <GROUP> Its crew. Waypoint 0 is left alone; the fight adds and removes its own after it.
    2: <OBJECT> The hunted aircraft
    3: <POSITION> Centre of the fighter's patrol zone
    4: <SCALAR> Radius of the zone (m). An aircraft outside it and over 3 km from the fighter has got away.
    5: <SCALAR> War tier 1..10 (default: the campaign's current tier)

Return Value:
    <STRING> How it ended: "KILLED" the aircraft is down; "EVADED", "WINCHESTER", "DAMAGED", "TIME" the
             fighter is going home; "LOST" the fighter is destroyed, disabled or no longer the enemy's

Scope: Server (the machine running the support routine)
Environment: Scheduled; returns when the fight is over
Public: No

Example:
    private _outcome = [_plane, _group, _targetObj, _suppCenter, _suppRadius] call A3A_fnc_asfFight;
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_plane", "_group", "_target", "_centre", "_radius", ["_tier", -1, [0]]];

if (_tier < 0) then { _tier = missionNamespace getVariable ["tierWar", 1] };
_tier = ((round _tier) max 1) min 10;
private _side = side _group;

// A plain number, or [value at tier 1, value at tier 10].
private _fnc_byTier = {
    params ["_name", "_default"];
    private _v = missionNamespace getVariable [_name, _default];
    if (_v isEqualType []) exitWith { linearConversion [1, 10, _tier, _v param [0, 0], _v param [1, 0], true] };
    _v
};
private _tick = (missionNamespace getVariable ["A3U_asfFightTick", 1]) max 0.25;
private _radarMinSpeed = missionNamespace getVariable ["A3U_asfRadarMinTargetSpeed", 450];
private _searchLead = missionNamespace getVariable ["A3U_asfSearchLead", 10];
private _vectorRange = missionNamespace getVariable ["A3U_asfVectorRange", 6000];
private _callInterval = missionNamespace getVariable ["A3U_airThreatCall_interval", 20];
private _extendDist = ["A3U_asfExtendDist", [4000, 3000]] call _fnc_byTier;
private _rules = [
    missionNamespace getVariable ["A3U_asfRadarMaxRange", 10000],
    missionNamespace getVariable ["A3U_asfMergeRange", 2000],
    missionNamespace getVariable ["A3U_asfPassRange", 500],
    ["A3U_asfMergeTime", [25, 45]] call _fnc_byTier,
    _extendDist,
    missionNamespace getVariable ["A3U_asfExtendTime", 30],
    ["A3U_asfFightTime", [300, 600]] call _fnc_byTier,
    missionNamespace getVariable ["A3U_asfBreakOffDamage", 0.4],
    missionNamespace getVariable ["A3U_asfSearchAfter", 8],
    ["A3U_asfLoseTime", [30, 60]] call _fnc_byTier
];
private _passRange = _rules select 2;

// Missiles are only counted if the fire control is holding some; a gun-only fighter fights on its time budget.
private _fnc_missiles = {
    private _r = _plane getVariable ["A3U_asfRadarLeft", -1];
    private _i = _plane getVariable ["A3U_asfIRLeft", -1];
    [_r max 0, _i max 0, _r >= 0 && { _i >= 0 }]
};
(call _fnc_missiles) params ["_r0", "_i0", "_counted0"];
private _countMissiles = _counted0 && { _r0 + _i0 > 0 };
private _radarTarget = !(_target isKindOf "Helicopter") && { getNumber (configOf _target >> "maxSpeed") >= _radarMinSpeed };

// ---- orders ------------------------------------------------------------------------------------
private _fnc_clearOrders = { while { count (waypoints _group) > 1 } do { deleteWaypoint [_group, 1] } };
private _fnc_height = { ((getPosASL _this) select 2) - ((getTerrainHeightASL (getPosASL _this)) max 0) };
private _fnc_attack = {
    call _fnc_clearOrders;
    _group reveal [_target, 4];
    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "RED";
    _group setSpeedMode "FULL";
    private _wp = _group addWaypoint [getPosATL _target, 0];
    _wp waypointAttachVehicle _target;
    _wp setWaypointType "DESTROY";
    _wp setWaypointSpeed "FULL";
    _group setCurrentWaypoint _wp;
    _plane flyInHeight -1;          // as the support routine always did for the attack
    _plane setVariable ["A3U_asfTarget", _target];
};
// Steered in from long range: free to fire, flying at the aircraft's position and about its height.
private _fnc_vector = {
    call _fnc_clearOrders;
    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "RED";
    _group setSpeedMode "FULL";
    private _wp = _group addWaypoint [getPosATL _target, 0];
    _wp setWaypointType "MOVE";
    _wp setWaypointSpeed "FULL";
    _group setCurrentWaypoint _wp;
    _plane flyInHeight (((_target call _fnc_height) max 300) min 2000);
    _plane setVariable ["A3U_asfTarget", _target];
};
// The order for an attacking state: steered in beyond the vector range, the attack inside it.
private _fnc_attackOrder = {
    params ["_dist"];
    _posture = ["ATTACK", "VECTOR"] select (_vectorRange > 0 && { _dist > _vectorRange * ([1, 1.25] select (_posture == "ATTACK")) });
    if (_posture == "VECTOR") then { call _fnc_vector } else { call _fnc_attack };
    _nextOrder = time + 5;
};
// Careless and holding fire, to a point or round it. The fire control gets no target, so no missile either.
private _fnc_quiet = {
    params ["_pos", "_type", "_height"];
    call _fnc_clearOrders;
    _plane setVariable ["A3U_asfTarget", objNull];
    _group setBehaviourStrong "CARELESS";
    _group setCombatMode "BLUE";
    _group setSpeedMode "FULL";
    private _wp = _group addWaypoint [_pos, 0];
    _wp setWaypointType _type;
    _wp setWaypointSpeed "FULL";
    if (_type == "LOITER") then {
        _wp setWaypointLoiterRadius 1200;
        _wp setWaypointLoiterAltitude _height;
    };
    _group setCurrentWaypoint _wp;
    _plane flyInHeight _height;
};
private _fnc_tellCrew = {
    private _players = (crew _target) select { isPlayer _x };
    if (_players isNotEqualTo []) then { _this remoteExecCall ["A3A_fnc_airThreatHUD", _players] };
};

// ---- the fight ---------------------------------------------------------------------------------
private _state = "INGRESS";
private _log = [[time, _state, "START"]];
_plane setVariable ["A3U_asfState", _state];
_plane setVariable ["A3U_asfFightLog", _log];
private _posture = "";          // "ATTACK", "VECTOR" or "" (running out, searching)
private _nextOrder = 0;
[_plane distance _target] call _fnc_attackOrder;
[_target, _plane] call A3A_fnc_airThreatCall;

private _outcome = "";
private _t0 = time;
private _stateSince = time;
private _last = time;
private _nextCall = time + _callInterval;
private _lastDist = _plane distance _target;
private _wasInside = false;
private _hadContact = false;
private _lostFor = 0;
private _seenPos = getPosASL _target;
private _seenVel = velocity _target;

while { true } do {
    sleep _tick;
    if !(alive _plane && { canFire _plane } && { alive (driver _plane) } && { side _plane == _side }) exitWith { _outcome = "LOST" };
    if !(alive _target) exitWith { _outcome = "KILLED" };

    private _now = time;
    private _dt = _now - _last;
    _last = _now;
    private _dist = _plane distance _target;
    // Out of the patrol zone and well clear of the fighter: it has been outrun.
    if ((_target distance2D _centre) > _radius && { (_target distance2D _plane) > 3000 }) exitWith { _outcome = "EVADED" };

    // Contact: line of sight, and above the ground clutter or close enough to see. The two limits are read
    // every step so they can be tuned while a fight is on.
    _lostFor = [
        _lostFor, _dt, terrainIntersectASL [getPosASL _plane, getPosASL _target], _target call _fnc_height, _dist,
        missionNamespace getVariable ["A3U_airJetLockBreakAlt", 70], missionNamespace getVariable ["A3U_asfVisualRange", 1500]
    ] call A3A_fnc_asfContactStep;
    if (_lostFor == 0) then {
        _hadContact = true;
        _seenPos = getPosASL _target;
        _seenVel = velocity _target;
    };
    // Until it has seen the aircraft once it is being steered in from the ground, and cannot lose it.
    if (!_hadContact) then { _lostFor = 0 };

    if (_state == "MERGE" && { _dist <= _passRange }) then { _wasInside = true };
    (call _fnc_missiles) params ["_radarLeft", "_irLeft"];
    private _hurt = damage _plane;
    {
        private _part = _plane getHitPointDamage _x;        // nothing at all if the aircraft has no such part
        if (!isNil "_part") then { _hurt = _hurt max _part };
    } forEach ["hitHull", "hitEngine", "hitEngine2", "hitFuel"];

    private _facts = [
        _dist, _wasInside, _dist > _lastDist, _lostFor,
        [-1, _radarLeft + _irLeft] select _countMissiles,
        _now - _t0, _hurt, _radarTarget && { _radarLeft > 0 }
    ];
    _lastDist = _dist;
    ([_state, _now - _stateSince, _facts, _rules] call A3A_fnc_asfFightStep) params ["_next", "_reason"];

    if (_next != _state) then {
        private _wasAttacking = _state in ["INGRESS", "LONGSHOT", "MERGE"];
        Debug_4("%1: %2 -> %3 (%4)",_plane,_state,_next,_reason);
        _state = _next;
        _stateSince = _now;
        _wasInside = false;
        _log pushBack [_now, _state, _reason];
        _plane setVariable ["A3U_asfState", _state];

        switch (_state) do {
            case "EXTEND": {
                // Straight on if the aircraft is already behind it, otherwise directly away from it.
                private _offNose = abs ((((_plane getRelDir _target) + 180) mod 360) - 180);
                private _dir = [_target getDir _plane, getDir _plane] select (_offNose > 90);
                _posture = "";
                [_plane getPos [_extendDist + 6000, _dir], "MOVE", ((_plane call _fnc_height) max 300) min 1500] call _fnc_quiet;
                ["FIGHTER", "EXTEND"] call _fnc_tellCrew;
            };
            case "SEARCH": {
                private _point = _seenPos vectorAdd (_seenVel vectorMultiply ((_lostFor min _searchLead) max 0));
                _point set [2, 0];
                _posture = "";
                [_point, "LOITER", 500] call _fnc_quiet;
                ["FIGHTER", "LOST"] call _fnc_tellCrew;
            };
            case "RTB": {};
            default {
                if (!_wasAttacking) then {
                    [_dist] call _fnc_attackOrder;
                    [_target, _plane] call A3A_fnc_airThreatCall;
                    _nextCall = _now + _callInterval;
                };
            };
        };
    };
    if (_state == "RTB") exitWith { _outcome = _reason };

    // While attacking, the order is given again when the range crosses the vector range, every 5 s while
    // it is being steered in (the waypoint has to follow the aircraft), and whenever the engine has ticked
    // its waypoint off (measured: it does that to a "destroy" waypoint when it loses track of the aircraft).
    if (_posture != "") then {
        private _want = ["ATTACK", "VECTOR"] select (_vectorRange > 0 && { _dist > _vectorRange * ([1, 1.25] select (_posture == "ATTACK")) });
        if (_want != _posture || { _posture == "VECTOR" && { _now >= _nextOrder } } || { currentWaypoint _group >= count (waypoints _group) }) then {
            [_dist] call _fnc_attackOrder;
        };
    };

    if (_now >= _nextCall) then {
        [_target, _plane] call A3A_fnc_airThreatCall;
        _nextCall = _now + _callInterval;
    };
};

_plane setVariable ["A3U_asfTarget", objNull];
_plane setVariable ["A3U_asfState", "RTB"];
_log pushBack [time, "END", _outcome];
call _fnc_clearOrders;
if (_outcome in ["EVADED", "WINCHESTER", "DAMAGED", "TIME"]) then {
    // Going home: careless and holding fire, or it would ignore the way home and fight on with its gun.
    _group setBehaviourStrong "CARELESS";
    _group setCombatMode "BLUE";
    ["FIGHTER_END", _outcome] remoteExecCall ["A3A_fnc_airThreatHUD", teamPlayer];
};
Debug_3("%1: fight with %2 over: %3",_plane,_target,_outcome);
_outcome
