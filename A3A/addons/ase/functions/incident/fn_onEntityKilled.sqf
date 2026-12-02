#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onEntityKilled
    Server EntityKilled mission EH (registered by A3U_ASE_fnc_startSystems): turns rebel kills
    into incidents. Only kills by rebels (teamPlayer) count. Rivals are ignored.

      enemy infantry        KILL_INF / KILL_POLICE (unitPrefix "police") / AIR_STRIKE (killer in aircraft)
      civilian              KILL_CIV, attributed to the enemy side that holds the nearest town
      enemy vehicle         KILL_AIR / CONVOY_HIT (tagged by the fn_convoy ASE hook) / AIR_STRIKE / KILL_VEH
                            severity = vehicle resource cost / A3A_balanceVehicleCost, clamped 0.5..3

    Each enemy loss then feeds one detector:
      garrison unit (has markerX and died inside that marker)  -> A3U_ASE_fnc_baseAssaultCheck
      anything else (patrol, convoy, QRF in transit)            -> A3U_ASE_fnc_ambushCheck

    Params: EntityKilled [victim, killer, instigator]
*/

params ["_victim", "_killer", "_instigator"];

if (!ASE_READY) exitWith {};
if (typeOf _victim isEqualTo "") exitWith {};

private _culprit = [_instigator, _killer] select (isNull _instigator);
if (isNull _culprit && { missionNamespace getVariable ["A3A_hasACE", false] }) then { _culprit = _victim getVariable ["ace_medical_lastDamageSource", objNull] };
if (side group _culprit != teamPlayer) exitWith {};

private _pos = getPosATL _victim;
private _fromAir = !isNull objectParent _culprit && { objectParent _culprit isKindOf "Air" };

if (_victim isKindOf "CAManBase") exitWith {
    if (_victim getVariable ["isRival", false]) exitWith {};
    private _vSide = side group _victim;

    if (_vSide == civilian) exitWith {
        if (citiesX isEqualTo []) exitWith {};
        private _city = [citiesX, _pos] call BIS_fnc_nearestPosition;
        private _owner = sidesX getVariable [_city, sideUnknown];
        if (_owner in [Occupants, Invaders]) then { ["KILL_CIV", _pos, _owner, 1, "kill"] call A3U_ASE_fnc_reportIncident };
    };
    if !(_vSide in [Occupants, Invaders]) exitWith {};

    private _type = call {
        if (_fromAir) exitWith { "AIR_STRIKE" };
        if (_victim getVariable ["unitPrefix", ""] isEqualTo "police") exitWith { "KILL_POLICE" };
        "KILL_INF"
    };
    [_type, _pos, _vSide, 1, "kill"] call A3U_ASE_fnc_reportIncident;

    private _marker = _victim getVariable ["markerX", ""];
    if (_marker isNotEqualTo "" && { _victim inArea _marker }) then {
        [_marker, _vSide] call A3U_ASE_fnc_baseAssaultCheck;
    } else {
        [_pos, _vSide, false] call A3U_ASE_fnc_ambushCheck;
    };
};

// Antistasi-created vehicles carry ownerSide (the same test upstream initServer uses).
private _vSide = _victim getVariable ["ownerSide", sideUnknown];
if !(_vSide in [Occupants, Invaders]) exitWith {};
private _vType = typeOf _victim;
if (_vType in ((missionNamespace getVariable ["A3A_faction_riv", createHashMap]) getOrDefault ["vehiclesRivals", []])) exitWith {};

private _vehCost = missionNamespace getVariable ["A3A_balanceVehicleCost", 110];
private _sev = (((missionNamespace getVariable ["A3A_vehicleResourceCosts", createHashMap]) getOrDefault [_vType, _vehCost]) / _vehCost max 0.5) min 3;
private _type = call {
    if (_victim isKindOf "Air") exitWith { "KILL_AIR" };
    if (_victim getVariable ["A3U_ASE_convoy", false]) exitWith { "CONVOY_HIT" };
    if (_fromAir) exitWith { "AIR_STRIKE" };
    "KILL_VEH"
};
[_type, _pos, _vSide, _sev, "kill"] call A3U_ASE_fnc_reportIncident;

// Vehicles parked inside a marker are base losses, everything else is a loss in transit.
private _inMarker = (markersX findIf { _pos inArea _x }) != -1;
if (!_inMarker && { !(_victim isKindOf "Air") }) then { [_pos, _vSide, true] call A3U_ASE_fnc_ambushCheck };
