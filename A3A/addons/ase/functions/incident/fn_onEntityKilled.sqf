#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onEntityKilled
    Server EntityKilled mission EH (registered by A3U_ASE_fnc_startSystems): turns rebel kills
    into incidents. Only kills by rebels (teamPlayer) count. Rivals are ignored.

      enemy infantry        KILL_INF / KILL_POLICE (unitPrefix "police") / AIR_STRIKE (killer in aircraft)
      civilian              KILL_CIV, attributed to the enemy side that holds the nearest town
      enemy vehicle         KILL_AIR / CONVOY_HIT (tagged by the fn_convoy ASE hook) / AIR_STRIKE /
                            EXPLOSIVE (mine / IED / charge, tagged by A3U_ASE_fnc_watchExplosive) / KILL_VEH
                            severity = vehicle resource cost / A3A_balanceVehicleCost, clamped 0.5..3

    Each enemy loss then feeds one detector:
      garrison unit (has markerX and died inside that marker)  -> A3U_ASE_fnc_baseAssaultCheck
      anything else (patrol, convoy, QRF in transit)            -> A3U_ASE_fnc_ambushCheck
    and, ASE_CRIT_DEFER seconds later, the base / roadblock auto-QRF (A3U_ASE_fnc_baseCritCheck).

    Stealth (Phase 5): while A3U_ASE_stealth is on, rebel kills of enemy infantry by a killer on
    foot are judged ASE_QUIET_DEFER seconds later. That gives the victim's owner time to run the
    quiet-kill test (fn_enemyUnitKilledEH ASE hook -> A3U_ASE_fnc_onQuietKill), which tags the
    body. A tagged body raises QUIET_KILL there and nothing here.

    Params: EntityKilled [victim, killer, instigator]
*/

params ["_victim", "_killer", "_instigator"];

if (!ASE_READY) exitWith {};
if (typeOf _victim isEqualTo "") exitWith {};

private _culprit = [_instigator, _killer] select (isNull _instigator);
if (isNull _culprit && { missionNamespace getVariable ["A3A_hasACE", false] }) then { _culprit = _victim getVariable ["ace_medical_lastDamageSource", objNull] };
if (side group _culprit != teamPlayer) exitWith {};

private _pos = getPosATL _victim;
private _origin = getPosATL _culprit;     // where the rebel fired from (Air doctrine SEAD target)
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

    private _fnc_infantry = {
        params ["_victim", "_pos", "_vSide", "_fromAir", "_origin"];
        if (_victim getVariable ["A3U_ASE_quiet", false]) exitWith {};
        private _type = call {
            if (_fromAir) exitWith { "AIR_STRIKE" };
            if (_victim getVariable ["unitPrefix", ""] isEqualTo "police") exitWith { "KILL_POLICE" };
            "KILL_INF"
        };
        [_type, _pos, _vSide, 1, "kill", true, _origin] call A3U_ASE_fnc_reportIncident;

        private _marker = _victim getVariable ["markerX", ""];
        // doctrine detachments (A3U_ASE_fnc_spawnExtras) are not garrison, but defend the base
        if (_marker isEqualTo "") then { _marker = _victim getVariable ["A3U_ASE_extraMarker", ""] };
        if (_marker isNotEqualTo "" && { _victim inArea _marker }) then {
            [_marker, _vSide] call A3U_ASE_fnc_baseAssaultCheck;
        } else {
            [_pos, _vSide, false] call A3U_ASE_fnc_ambushCheck;
        };
        if (ASE_FLAG("A3U_ASE_autoQRF")) then {
            [{ _this spawn A3U_ASE_fnc_baseCritCheck }, [_pos, _vSide, _marker, _origin], ASE_CRIT_DEFER] call CBA_fnc_waitAndExecute;
        };
    };
    if (ASE_FLAG("A3U_ASE_stealth") && { isNull objectParent _culprit }) then {
        [_fnc_infantry, [_victim, _pos, _vSide, _fromAir, _origin], ASE_QUIET_DEFER] call CBA_fnc_waitAndExecute;
    } else {
        [_victim, _pos, _vSide, _fromAir, _origin] call _fnc_infantry;
    };
};

// Antistasi-created vehicles carry ownerSide (the same test upstream initServer uses).
private _vSide = _victim getVariable ["ownerSide", sideUnknown];
if !(_vSide in [Occupants, Invaders]) exitWith {};
private _vType = typeOf _victim;
if (_vType in ((missionNamespace getVariable ["A3A_faction_riv", createHashMap]) getOrDefault ["vehiclesRivals", []])) exitWith {};

private _vehCost = missionNamespace getVariable ["A3A_balanceVehicleCost", 110];
private _sev = (((missionNamespace getVariable ["A3A_vehicleResourceCosts", createHashMap]) getOrDefault [_vType, _vehCost]) / _vehCost max 0.5) min 3;
private _explosive = _victim getVariable ["A3U_ASE_explosive", false];    // A3U_ASE_fnc_watchExplosive
private _type = call {
    if (_victim isKindOf "Air") exitWith { "KILL_AIR" };
    if (_victim getVariable ["A3U_ASE_convoy", false]) exitWith { "CONVOY_HIT" };
    if (_fromAir) exitWith { "AIR_STRIKE" };
    if (_explosive) exitWith { "EXPLOSIVE" };
    "KILL_VEH"
};
[_type, _pos, _vSide, _sev, "kill", true, _origin] call A3U_ASE_fnc_reportIncident;
// a mined convoy vehicle is both: the explosive part feeds Asymmetric doctrine, without a second response
if (_explosive && { _type != "EXPLOSIVE" }) then { ["EXPLOSIVE", _pos, _vSide, _sev, "kill", false, _origin] call A3U_ASE_fnc_reportIncident };

// Vehicles parked inside a marker are base losses, everything else is a loss in transit.
private _inMarker = (markersX findIf { _pos inArea _x }) != -1;
if (!_inMarker && { !(_victim isKindOf "Air") }) then { [_pos, _vSide, true] call A3U_ASE_fnc_ambushCheck };
if (ASE_FLAG("A3U_ASE_autoQRF")) then {
    [{ _this spawn A3U_ASE_fnc_baseCritCheck }, [_pos, _vSide, "", _origin], ASE_CRIT_DEFER] call CBA_fnc_waitAndExecute;
};
