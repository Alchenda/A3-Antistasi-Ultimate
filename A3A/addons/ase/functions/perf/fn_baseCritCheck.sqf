#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_baseCritCheck
    Base and roadblock auto-QRF (DESIGN.md 5.9). Server, run ASE_CRIT_DEFER (2 s) after an enemy
    loss, so the upstream garrison update and recent-damage entry of that kill have landed.

    Site: the victim's garrison marker if it is a military site, else the nearest military site or
    roadblock of the side within 300 m of the loss. The site must be held by the side and spawned.
    Critical when
      lossFrac = 1 - garrison units left / full garrison size (A3A_fnc_garrisonSize)   >= A3U_ASE_baseCritLoss (0.4)
      or upstream recent damage of the side within 300 m (A3A_fnc_getRecentDamage)    >= A3U_ASE_baseCritDamage (60)
    Roadblocks have no counted garrison, so only the damage test applies to them.
    lossFrac is stored in the region's baseDamage (saved; DESIGN.md 4).

    A critical site gets a 2-vehicle QRFLAND (else QRFAIR) via upstream createSupport, with the
    site as caller so upstream spend tracking and the regional ledger see it, aimed at the attacker
    when known. Not when: the per-site cooldown A3U_ASE_baseQRFCooldown (15 min) runs, an upstream
    TROOPS strike of the side is active within 500 m (dedupe with the ladder and requestSupport),
    or the region's ledger cannot pay (budgets on).

    Params:  0 _pos <POS>  1 _side <SIDE>  2 _marker <STRING> victim's garrison marker or ""  3 _targPos <POS> attacker or []
    Returns: <STRING> support name, "" if none was sent
*/

params ["_pos", "_side", ["_marker", ""], ["_targPos", []]];
if (!ASE_FLAG("A3U_ASE_autoQRF")) exitWith { "" };
private _state = ASE_STATE;
// the last decision, for the debug dump and the self-test: [site, reason]
private _fnc_out = { params ["_reason", ["_name", ""]]; _state set ["lastCrit", [_marker, _reason]]; _name };

private _military = airportsX + milbases + outposts + seaports + factories + resourcesX;
private _controls = missionNamespace getVariable ["controlsX", []];
if !(_marker in _military) then {
    private _near = (_military + _controls) select { sidesX getVariable [_x, sideUnknown] == _side && { markerPos _x distance2D _pos < 300 } };
    _marker = if (_near isEqualTo []) then { "" } else { [_near, _pos] call BIS_fnc_nearestPosition };
};
if (_marker isEqualTo "") exitWith { ["no site"] call _fnc_out };
if (sidesX getVariable [_marker, sideUnknown] != _side) exitWith { ["not held"] call _fnc_out };
if ((spawner getVariable [_marker, 2]) == 2) exitWith { ["not spawned"] call _fnc_out };

private _centre = markerPos _marker;
private _isBase = _marker in _military;
private _lossFrac = 0;
if (_isBase) then {
    private _full = [_marker, true] call A3A_fnc_garrisonSize;
    if (_full > 0) then { _lossFrac = ((1 - count (garrison getVariable [_marker, []]) / _full) max 0) min 1 };
    private _region = (_state get "regions") getOrDefault [[_marker] call A3U_ASE_fnc_regionOf, createHashMap];
    if ("baseDamage" in _region) then { (_region get "baseDamage") set [_marker, [_lossFrac, serverTime]] };
};
private _damage = if (isNil "A3A_recentDamageOcc") then { 0 } else { [_side, _centre, 300] call A3A_fnc_getRecentDamage };

private _critLoss = missionNamespace getVariable ["A3U_ASE_baseCritLoss", 0.4];
private _critDmg = missionNamespace getVariable ["A3U_ASE_baseCritDamage", 60];
if (_lossFrac < _critLoss && { _damage < _critDmg }) exitWith { ["not critical"] call _fnc_out };

private _why = format ["loss %1 damage %2", _lossFrac toFixed 2, round _damage];
private _cd = _state get "baseQRF";
if (serverTime < (_cd getOrDefault [_marker, -1])) exitWith { ASE_LOG_2("ASE auto-QRF: %1 critical (%2) - cooldown",_marker,_why); ["cooldown"] call _fnc_out };
private _troopsNear = -1 != (missionNamespace getVariable ["A3A_supportStrikes", []]) findIf {
    _x params ["_sside", "_btype", "_starg", "_endtime"];
    _sside == _side && { _btype == "TROOPS" } && { _endtime > time } && { _starg distance2D _centre < 500 }
};
if (_troopsNear) exitWith { ASE_LOG_2("ASE auto-QRF: %1 critical (%2) - a QRF is already coming",_marker,_why); ["dedupe"] call _fnc_out };

private _maxSpend = 2 * (missionNamespace getVariable ["A3A_balanceVehicleCost", 110]);
private _regionId = [_marker] call A3U_ASE_fnc_regionOf;
if (ASE_FLAG("A3U_ASE_budgets") && { ([_regionId, _side] call A3U_ASE_fnc_budgetAvailable) < _maxSpend }) exitWith {
    Info_2("ASE auto-QRF: %1 critical (%2) - region budget too low",_marker,_why);
    ["budget"] call _fnc_out
};

private _target = [_centre, _targPos] select (count _targPos >= 2 && { _targPos distance2D _centre < 600 });
private _caller = [_centre select 0, _centre select 1];
private _name = ["QRFLAND", _side, _caller, _maxSpend, objNull, _target, 0.5] call A3A_fnc_createSupport;
if (_name isEqualTo "") then { _name = ["QRFAIR", _side, _caller, _maxSpend, objNull, _target, 0.5] call A3A_fnc_createSupport };
if (_name isEqualTo "") exitWith { Info_2("ASE auto-QRF: %1 critical (%2) - no QRF available",_marker,_why); ["unavailable"] call _fnc_out };

_cd set [_marker, serverTime + 60 * (missionNamespace getVariable ["A3U_ASE_baseQRFCooldown", 15])];
[false] call A3U_ASE_fnc_budgetSync;
Info_4("ASE auto-QRF: %1 critical (%2) -> %3 to %4",_marker,_why,_name,_target);
["sent", _name] call _fnc_out
