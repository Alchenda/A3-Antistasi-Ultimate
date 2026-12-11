#include "..\defines.inc"
FIX_LINE_NUMBERS()
/*
Author: Antistasi Ultimate
    Spotting loop for a spawned rebel watchpost. Makes the watchpost an actual lookout:

      1. REVEAL: every tick, enemy (Occupant / Invader) men, land vehicles, aircraft and boats inside
         the spotting radius are checked for line of sight from each living, conscious watchpost
         unit's eyes (checkVisibility, so terrain, buildings and vegetation block it). Anything seen
         is revealed to the watchpost group, with knowledge scaled by how clearly and how close it is.

      2. SHARE: every target the watchpost group knows well enough (scripted reveal OR the engine's
         own spotting) is radioed to friendly rebel garrisons - AI groups whose leader carries the
         "markerX" tag of a rebel-owned marker (outposts, roadblocks, emplacements, other watchposts,
         HQ) - when the target is within the share radius of that garrison. Shared knowledge is the
         watchpost's knowledge times a degrade factor.

    The spotting radius shrinks at night / in fog, using the same darkness math (and A3U_nightAir_*
    anchor knobs) as fn_groundDetection, so air, ground and watchpost darkness all read identically.

    Rebel side knowledge also rises as a side effect, so revealed enemy vehicles that already use
    A3A_fnc_inmuneConvoy (patrols, QRF vehicles) can appear on the map via the existing
    "teamPlayer knowsAbout > 1.4" check.

    LOCALITY: started from SCRT_fnc_outpost_createWatchpostDistance on the machine that spawned the
    watchpost group (server or HC), so the group is local here and its knowsAbout is authoritative.
    Other garrisons may be owned elsewhere; intel reaches them through
    SCRT_fnc_outpost_watchpostReceiveIntel, called directly when local and remoteExec'd to the
    group leader's machine otherwise.

    The loop ends when the marker despawns, the watchpost is removed, or the whole team is dead.
    Tunables: A3U_watchpost_* in fn_initVarUltimate.sqf.

Arguments:
    0: <STRING> Watchpost marker
    1: <GROUP>  The watchpost's spawned sniper group

Return Value:
    <NIL>

Scope: Server / HC (where the watchpost group is local)
Environment: Scheduled
Public: No

Example:
    [_markerX, _groupX] spawn SCRT_fnc_outpost_watchpostSpotting;
*/

params ["_markerX", "_groupX"];

if !(missionNamespace getVariable ["A3U_watchpost_spotting", true]) exitWith {};

private _origin = getMarkerPos _markerX;
private _enemySides = [Occupants, Invaders];

Debug_1("Watchpost spotting started at %1", _markerX);

while {
    !isNull _groupX
    && {(spawner getVariable [_markerX, 2]) != 2}
    && {_markerX in watchpostsFIA}
    && {(units _groupX) findIf {alive _x} != -1}
} do {
    private _interval = missionNamespace getVariable ["A3U_watchpost_interval", 10];

    // Live toggle: idle (don't exit) so turning it back on mid-mission resumes this watchpost.
    if !(missionNamespace getVariable ["A3U_watchpost_spotting", true]) then { sleep _interval; continue };

    // Only conscious, living team members can look.
    private _observers = (units _groupX) select { alive _x && {lifeState _x != "INCAPACITATED"} };
    if (_observers isEqualTo []) then { sleep _interval; continue };

    // Darkness 0..1 (day..pitch black), fog folded in. Same anchors as fn_groundDetection.
    private _brightDay   = missionNamespace getVariable ["A3U_nightAir_brightDay", 25];
    private _brightNight = missionNamespace getVariable ["A3U_nightAir_brightNight", 1];
    private _fogWeight   = missionNamespace getVariable ["A3U_nightAir_fogWeight", 0.8];
    getLighting params ["", "_brightness"];
    private _darkBase = linearConversion [_brightDay, _brightNight, _brightness, 0, 1, true];
    private _vis = [_origin, false] call A3A_fnc_fogCheck;
    private _dark = (_darkBase max ((1 - _vis) * _fogWeight)) min 1;

    private _baseRadius = missionNamespace getVariable ["A3U_watchpost_radius", 1000];
    private _nightMul   = missionNamespace getVariable ["A3U_watchpost_nightRadiusMul", 0.5];
    private _radius     = _baseRadius * linearConversion [0, 1, _dark, 1, _nightMul, true];

    private _maxTargets = missionNamespace getVariable ["A3U_watchpost_maxTargets", 24];
    private _minVis     = missionNamespace getVariable ["A3U_watchpost_minVisibility", 0.3];
    private _maxK       = missionNamespace getVariable ["A3U_watchpost_revealKnowledge", 2.5];
    private _farFactor  = missionNamespace getVariable ["A3U_watchpost_farFactor", 0.6];

    // Enemy candidates, nearest first, capped. `side` of a captive man or an empty vehicle is
    // civilian, so surrendered units and abandoned hulls drop out naturally.
    private _ranked = (_origin nearEntities [["CAManBase", "LandVehicle", "Air", "Ship"], _radius])
        select { alive _x && {(side _x) in _enemySides} }
        apply { [_x distance2D _origin, _x] };
    _ranked sort true;
    if (count _ranked > _maxTargets) then { _ranked resize _maxTargets };

    // 1. REVEAL to the watchpost team: best line of sight from any observer.
    {
        _x params ["_dist", "_tgt"];
        private _tgtPos = aimPos _tgt;
        private _best = 0;
        {
            private _v = [_x, "VIEW", _tgt] checkVisibility [eyePos _x, _tgtPos];
            if (_v > _best) then { _best = _v };
            if (_best >= 1) exitWith {};
        } forEach _observers;

        if (_best >= _minVis) then {
            private _k = _maxK * _best * linearConversion [0, _radius, _dist, 1, _farFactor, true];
            _groupX reveal [_tgt, _k];
        };
    } forEach _ranked;

    // 2. SHARE with friendly rebel garrisons.
    if (missionNamespace getVariable ["A3U_watchpost_shareIntel", true]) then {
        private _shareMin    = missionNamespace getVariable ["A3U_watchpost_shareMinKnowledge", 1.5];
        private _shareMul    = missionNamespace getVariable ["A3U_watchpost_shareMul", 0.8];
        private _shareRadius = missionNamespace getVariable ["A3U_watchpost_shareRadius", 1500];

        // What the watchpost knows well enough to report (includes the engine's own spotting).
        private _intel = [];
        {
            _x params ["", "_tgt"];
            private _known = _groupX knowsAbout _tgt;
            if (_known >= _shareMin) then { _intel pushBack [_tgt, (_known * _shareMul) min 4] };
        } forEach _ranked;

        if (_intel isNotEqualTo []) then {
            // Rebel garrison groups that could be in range of any reported target.
            private _reach = _radius + _shareRadius;
            private _sent = 0;
            {
                private _grp = _x;
                if (_grp isEqualTo _groupX || {side _grp != teamPlayer}) then { continue };
                private _leader = leader _grp;
                if (!alive _leader || {isPlayer _leader}) then { continue };
                private _mk = _leader getVariable ["markerX", ""];
                if (_mk isEqualTo "" || {(sidesX getVariable [_mk, sideUnknown]) != teamPlayer}) then { continue };
                private _gPos = getPosATL _leader;
                if (_gPos distance2D _origin > _reach) then { continue };

                private _forGroup = _intel select { (_x select 0) distance2D _gPos <= _shareRadius };
                if (_forGroup isEqualTo []) then { continue };

                if (local _grp) then {
                    [_grp, _forGroup] call SCRT_fnc_outpost_watchpostReceiveIntel;
                } else {
                    [_grp, _forGroup] remoteExec ["SCRT_fnc_outpost_watchpostReceiveIntel", _leader];
                };
                _sent = _sent + 1;
            } forEach allGroups;

            Debug_3("Watchpost %1 reported %2 contacts to %3 garrison groups", _markerX, count _intel, _sent);
        };
    };

    sleep _interval;
};

Debug_1("Watchpost spotting ended at %1", _markerX);

nil;
