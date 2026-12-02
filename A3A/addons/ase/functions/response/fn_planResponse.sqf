#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_planResponse
    Deterministic response planner (DESIGN.md 5.3). Pure: reads state, changes nothing.

    score = pressure * locMul * (1 + heat/100) * tierMul * A3U_ASE_responseSensitivity
      pressure  sum of sev*value over this side's incidents within 500 m in the last 300 s
                (the new incident is already in the buffer, so a lone kill counts once)
      locMul    0.6 + the best defence multiplier of a friendly support marker within 1 km,
                falling off with distance (same data and shape as upstream maxDefenceSpend)
      heat, tierMul  the region's HEAT and x1.25 from tier 2 (Targeted); both neutral (0, 1)
                while A3U_ASE_heat is off

    HEAT tier rules (DESIGN.md 5.5, only while A3U_ASE_heat is on):
      tier 0 Routine   rungs 3 and 4 refused (ladder at most rung 2)
      tier >= 1 Alert  a town incident always gets at least police (rung 1 threshold waived);
                       COIN doctrine L2 does the same (search sweeps, DESIGN.md 5.6)
      tier 4 Hunt      rung 5 (HQ raid, A3U_ASE_fnc_rungHQRaid) is legal when the score meets its
                       threshold, the side's HQ search circle contains Synd_HQ, the side does not
                       already know the HQ (A3A_curHQInfo < 1) and the side's 60 min cooldown is over

    A rung is legal when ALL hold:
      score >= ASE_RUNG_THRESH; rung 1 only in a town context with the police flag on;
      region cooldown for that rung elapsed; per-region cap and A3U_ASE_maxConcurrent not hit;
      the side's defence pool covers the rung cost; with A3U_ASE_budgets on, so does the region's
      ledger minus the holds of reserved responses (A3U_ASE_fnc_budgetAvailable, DESIGN.md 4.4);
      for rungs >= 2 no upstream TROOPS strike
      of that side is active within 500 m (dedupe with requestSupport/markerChange QRFs).

    Params:  0 _record <ARRAY> incident record from A3U_ASE_fnc_reportIncident
    Returns: [rung, score, reason, options]
             rung    highest legal rung, 0 = log only
             reason  why the highest rung whose threshold was met was refused ("" if chosen)
             options [[rung, cost], ...] every legal rung, highest first (LLM option set, Phase 8)
             rung 5 is reported first when legal; the caller applies it and re-plans for a
             dispatched rung (an HQ raid adds to the local response, it does not replace it)
*/

params ["_record"];
_record params ["_t", "_type", "_pos", "_side", "_sev", "_value", "_regionId", "_source"];

private _state = ASE_STATE;
private _now = serverTime;
private _region = (_state get "regions") getOrDefault [_regionId, createHashMap];
private _heatOn = ASE_FLAG("A3U_ASE_heat");
private _heat = [0, _region getOrDefault ["heat", 0]] select _heatOn;
private _tier = [-1, _region getOrDefault ["tier", 0]] select _heatOn;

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
private _score = _pressure * (0.6 + _defMul) * (1 + _heat / 100) * ([1, 1.25] select (_tier >= 2)) * _sens;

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
private _budgetOn = ASE_FLAG("A3U_ASE_budgets");
// COIN doctrine L2 (search sweeps): like HEAT Alert, every town incident gets at least police
private _coinSweeps = ASE_FLAG("A3U_ASE_domains") && { ((_region getOrDefault ["doctrine", [0, 0, 0, 0, 0]]) select ASE_DOM_COIN) >= 2 };
private _avail = [1e9, [_regionId, _side] call A3U_ASE_fnc_budgetAvailable] select _budgetOn;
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
        if (_score < (ASE_RUNG_THRESH select _r) && { !(_r == 1 && { _tier >= 1 || { _coinSweeps } } && { _townCtx }) }) exitWith { "below threshold" };
        if (_tier == 0 && { _r >= 3 }) exitWith { "heat tier 0 caps at rung 2" };
        if (_r == 1 && { !_townCtx }) exitWith { "not a town incident" };
        if (_r == 1 && { !ASE_FLAG("A3U_ASE_police") }) exitWith { "police flag off" };
        if (_now < _cooldowns getOrDefault [str _r, 0]) exitWith { "cooldown" };
        if (count _active >= _maxConc) exitWith { "global cap" };
        if ({ (_x select 1) == _r && { (_x select 2) == _regionId } } count _active >= (ASE_RUNG_REGIONCAP select _r)) exitWith { "region cap" };
        if (_pool < _vehCost * (ASE_RUNG_COSTMUL select _r)) exitWith { "unaffordable" };
        if (_avail < _vehCost * (ASE_RUNG_COSTMUL select _r)) exitWith { "region budget" };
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

// ---------------------------------------------------------------- rung 5: HQ raid (Hunt tier)
if (_tier >= 4 && { _score >= (ASE_RUNG_THRESH select 5) }) then {
    private _key = ["occ", "inv"] select (_side == Invaders);
    ((_state get "hqSearch") get _key) params ["_centre", "_radius", "_weight"];
    private _known = missionNamespace getVariable [["A3A_curHQInfoOcc", "A3A_curHQInfoInv"] select (_side == Invaders), 0];
    if (_weight > 0
        && { markerPos "Synd_HQ" distance2D _centre < _radius }
        && { _known < 1 }
        && { _now >= (_state get "hqRaidAt") getOrDefault [_key, 0] }) then {
        _options = [[5, 0]] + _options;
    };
};

private _rung = if (_options isEqualTo []) then { 0 } else { (_options select 0) select 0 };
[_rung, _score, _reason, _options]
