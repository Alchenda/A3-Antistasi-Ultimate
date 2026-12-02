#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_planResponse
    Deterministic response planner (DESIGN.md 5.3). Pure: reads state, changes nothing.

    score = pressure * locMul * (1 + heat/100) * A3U_ASE_responseSensitivity
      pressure  sum of sev*value over this side's incidents within 500 m in the last 300 s
                (the new incident is already in the buffer, so a lone kill counts once)
      locMul    0.6 + the best defence multiplier of a friendly support marker within 1 km,
                falling off with distance (same data and shape as upstream maxDefenceSpend)

    A rung is legal when ALL hold:
      score >= ASE_RUNG_THRESH; rung 1 only in a town context with the police flag on;
      region cooldown for that rung elapsed; per-region cap and A3U_ASE_maxConcurrent not hit;
      the side's defence pool covers the rung cost; for rungs >= 2 no upstream TROOPS strike
      of that side is active within 500 m (dedupe with requestSupport/markerChange QRFs).

    Params:  0 _record <ARRAY> incident record from A3U_ASE_fnc_reportIncident
    Returns: [rung, score, reason, options]
             rung    highest legal rung, 0 = log only
             reason  why the highest rung whose threshold was met was refused ("" if chosen)
             options [[rung, cost], ...] every legal rung, highest first (LLM option set, Phase 8)
*/

params ["_record"];
_record params ["_t", "_type", "_pos", "_side", "_sev", "_value", "_regionId", "_source"];

private _state = ASE_STATE;
private _now = serverTime;
private _region = (_state get "regions") getOrDefault [_regionId, createHashMap];
private _heat = _region getOrDefault ["heat", 0];

// ---------------------------------------------------------------- score
private _pressure = 0;
{
    _x params ["_it", "", "_ipos", "_iside", "_isev", "_ivalue"];
    if (_iside == _side && { _it > _now - 300 } && { _ipos distance2D _pos < 500 }) then {
        _pressure = _pressure + _isev * _ivalue;
    };
} forEach (_state get "incidents");

private _defMul = 0;
if (!isNil "A3A_supportMarkersXYI") then {
    {
        private _mrkType = A3A_supportMarkerTypes select (_x select 2);
        if (sidesX getVariable [_mrkType select 0, sideUnknown] == _side) then {
            _defMul = _defMul max ((_mrkType select 3) * (1 - (_x distance2D _pos) / 1000));
        };
    } forEach (A3A_supportMarkersXYI inAreaArray [_pos, 1000, 1000]);
};
private _sens = missionNamespace getVariable ["A3U_ASE_responseSensitivity", 1];
private _score = _pressure * (0.6 + _defMul) * (1 + _heat / 100) * _sens;

// ---------------------------------------------------------------- legality
private _types = call A3U_ASE_fnc_incidentTypes;
private _townCtx = ((_types getOrDefault [_type, [0, 0, false]]) select 2) || {
    private _city = citiesX findIf { _pos inArea _x };
    _city != -1 && { sidesX getVariable [citiesX select _city, sideUnknown] != teamPlayer }
};

private _active = _state get "activeResponses";
private _maxConc = missionNamespace getVariable ["A3U_ASE_maxConcurrent", 4];
private _pool = missionNamespace getVariable [["A3A_resourcesDefenceInv", "A3A_resourcesDefenceOcc"] select (_side == Occupants), 0];
private _vehCost = missionNamespace getVariable ["A3A_balanceVehicleCost", 110];
private _cooldowns = _region getOrDefault ["cooldowns", createHashMap];
private _troopsNear = -1 != (missionNamespace getVariable ["A3A_supportStrikes", []]) findIf {
    _x params ["_sside", "_btype", "_starg", "_endtime"];
    _sside == _side && { _btype == "TROOPS" } && { _endtime > time } && { _starg distance2D _pos < 500 }
};

private _options = [];
private _reason = "";
private _reasonSet = false;
for "_r" from ASE_RUNG_MAX to 1 step -1 do {
    private _why = call {
        if (_score < (ASE_RUNG_THRESH select _r)) exitWith { "below threshold" };
        if (_r == 1 && { !_townCtx }) exitWith { "not a town incident" };
        if (_r == 1 && { !ASE_FLAG("A3U_ASE_police") }) exitWith { "police flag off" };
        if (_now < _cooldowns getOrDefault [str _r, 0]) exitWith { "cooldown" };
        if (count _active >= _maxConc) exitWith { "global cap" };
        if ({ (_x select 1) == _r && { (_x select 2) == _regionId } } count _active >= (ASE_RUNG_REGIONCAP select _r)) exitWith { "region cap" };
        if (_pool < _vehCost * (ASE_RUNG_COSTMUL select _r)) exitWith { "unaffordable" };
        if (_r >= 2 && { _troopsNear }) exitWith { "upstream QRF already near" };
        ""
    };
    if (_why isEqualTo "") then {
        _options pushBack [_r, round (_vehCost * (ASE_RUNG_COSTMUL select _r))];
    } else {
        // remember why the most ambitious rung the score earned was refused
        if (!_reasonSet && { _why isNotEqualTo "below threshold" } && { _options isEqualTo [] }) then { _reason = format ["rung %1: %2", _r, _why]; _reasonSet = true };
    };
};
if (!_reasonSet && { _options isEqualTo [] }) then { _reason = "below threshold" };

private _rung = if (_options isEqualTo []) then { 0 } else { (_options select 0) select 0 };
[_rung, _score, _reason, _options]
