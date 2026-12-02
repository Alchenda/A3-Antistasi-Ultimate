#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_doctrineReact
    Incident-driven doctrine effects (DESIGN.md 5.6), server, after the incident was recorded.
    Each effect has its own cooldown (state "doctrineCd", key "<effect>:<region or side>").

      Air  L2  (KILL_AIR, AIR_STRIKE with a known origin): the rebels at the origin are revealed to
               every group of the side within 3 km (recon fallback, D-53); cooldown 5 min
      Air  L3  same incidents: SEAD at the origin, CAS -> AIRSTRIKE -> MORTAR (A3U_ASE_fnc_doctrineSEAD);
               cooldown 15 min per side
      COIN L1  (GUNFIRE_TOWN, KILL_CIV, KILL_POLICE, BODY_FOUND): a counter-sniper pair on high
               ground near the incident (A3U_ASE_fnc_coinSniper); cooldown 15 min per region
      Asym L1  (AMBUSH, EXPLOSIVE): indirect fire on the spot, MORTAR -> ARTILLERY -> HOWITZER via
               A3U_ASE_fnc_rungArea (its friendly / town safety checks apply); cooldown 10 min per region
      Asym L3  (AMBUSH): the nearest marker is added to the upstream killZones of the side's bases
               within 5 km, so convoys avoid the ambush route (fn_findBasesForConvoy)
    COIN L2 (police at any town incident) lives in the planner, COIN L3 in the lockdown list,
    Air L1 in A3U_ASE_fnc_onAIVehicle, Logistics in fn_convoy and A3U_ASE_fnc_onLocationSpawn,
    Base in A3U_ASE_fnc_onLocationSpawn, Asym L2 in A3U_ASE_fnc_counterDrone.

    Params: 0 _record <ARRAY> incident record (index 8 = origin position, optional)
*/

params ["_record"];
if (!ASE_FLAG("A3U_ASE_domains")) exitWith {};
_record params ["", "_type", "_pos", "_side", "", "", "_regionId"];
private _origin = _record param [8, []];

private _state = ASE_STATE;
private _region = (_state get "regions") getOrDefault [_regionId, createHashMap];
if !("doctrine" in _region) exitWith {};
private _lv = _region get "doctrine";
private _now = serverTime;
if !("doctrineCd" in _state) then { _state set ["doctrineCd", createHashMap] };
private _cd = _state get "doctrineCd";
private _fnc_ready = {
    params ["_key", "_secs"];
    if (_now < (_cd getOrDefault [_key, -1]) ) exitWith { false };
    _cd set [_key, _now + _secs];
    true
};
private _sideKey = ["occ", "inv"] select (_side == Invaders);

if (_type in ["KILL_AIR", "AIR_STRIKE"] && { _origin isNotEqualTo [] }) then {
    private _air = (_lv select ASE_DOM_AIR) max ((_state get "globalDoctrine") select ASE_DOM_AIR);
    if (_air >= 2 && { ["recon:" + _sideKey, 300] call _fnc_ready }) then {
        private _rebels = (units teamPlayer) inAreaArray [_origin, 60, 60];
        private _groups = allGroups select { side _x == _side && { alive leader _x } && { (leader _x) distance2D _origin < 3000 } };
        {
            private _g = _x;
            { [_g, [_x, 2.5]] remoteExec ["reveal", leader _g] } forEach _rebels;
        } forEach _groups;
        Info_3("ASE doctrine Air L2: %1 rebels at %2 revealed to %3 groups",count _rebels,_origin,count _groups);
    };
    if (_air >= 3 && { ["sead:" + _sideKey, 900] call _fnc_ready }) then {
        [_side, _origin] spawn A3U_ASE_fnc_doctrineSEAD;
    };
};

if (_type in ["GUNFIRE_TOWN", "KILL_CIV", "KILL_POLICE", "BODY_FOUND"] && { (_lv select ASE_DOM_COIN) >= 1 }) then {
    if (["sniper:" + _regionId, 900] call _fnc_ready) then { [_side, _pos] call A3U_ASE_fnc_coinSniper };
};

if (_type in ["AMBUSH", "EXPLOSIVE"]) then {
    private _asym = _lv select ASE_DOM_ASYM;
    if (_asym >= 1 && { ["indirect:" + _regionId, 600] call _fnc_ready }) then {
        [_side, _pos, _regionId] spawn {
            params ["_side", "_pos", "_regionId"];
            private _name = [_side, _pos] call A3U_ASE_fnc_rungArea;
            if (_name isEqualTo "") then { _name = "none" };
            Info_3("ASE doctrine Asym L1: indirect fire at %1 in %2 -> %3",_pos,_regionId,_name);
        };
    };
    if (_asym >= 3 && { _type == "AMBUSH" } && { !isNil "killZones" }) then {
        private _near = [markersX, _pos] call BIS_fnc_nearestPosition;
        private _bases = (airportsX + milbases + outposts) select { sidesX getVariable [_x, sideUnknown] == _side && { markerPos _x distance2D _pos < 5000 } };
        {
            private _kz = killZones getVariable [_x, []];
            _kz pushBack _near;
            killZones setVariable [_x, _kz, true];
        } forEach _bases;
        Info_3("ASE doctrine Asym L3: %1 added to the killZones of %2 bases (ambush at %3)",_near,count _bases,_pos);
    };
};
