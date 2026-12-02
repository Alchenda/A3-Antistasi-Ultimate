#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_domainAdd
    Feeds an incident into the region's five domain scores (DESIGN.md 5.6):
      score_d += weight(type -> d) x sev x A3U_ASE_domainGain, clamped to 0..100

      Air         KILL_AIR 8, AIR_STRIKE 5
      Logistics   CONVOY_HIT 8, INFRA_LOST of a factory / resource / seaport 10
      Base        BASE_ASSAULT 6, INFRA_LOST of an airport / military base / outpost 10
      COIN        GUNFIRE_TOWN 2, KILL_CIV 4, KILL_POLICE 4, BODY_FOUND 3
      Asymmetric  AMBUSH 8, EXPLOSIVE 6, QUIET_KILL 1
    INFRA_LOST carries the captured marker as its source (fn_onMarkerChange).
    Levels change only in the tick (hysteresis and dwell, A3U_ASE_fnc_domainTick).

    Params: 0 _record <ARRAY> incident record
*/

params ["_record"];
if (!ASE_FLAG("A3U_ASE_domains")) exitWith {};
_record params ["", "_type", "", "", "_sev", "", "_regionId", "_source"];

private _region = (ASE_STATE get "regions") getOrDefault [_regionId, createHashMap];
if !("domains" in _region) exitWith {};

private _adds = switch (_type) do {
    case "KILL_AIR":     { [[ASE_DOM_AIR, 8]] };
    case "AIR_STRIKE":   { [[ASE_DOM_AIR, 5]] };
    case "CONVOY_HIT":   { [[ASE_DOM_LOGISTICS, 8]] };
    case "BASE_ASSAULT": { [[ASE_DOM_BASE, 6]] };
    case "INFRA_LOST":   {
        if (_source in factories || { _source in resourcesX } || { _source in seaports }) then { [[ASE_DOM_LOGISTICS, 10]] } else { [[ASE_DOM_BASE, 10]] }
    };
    case "GUNFIRE_TOWN": { [[ASE_DOM_COIN, 2]] };
    case "KILL_CIV";
    case "KILL_POLICE":  { [[ASE_DOM_COIN, 4]] };
    case "BODY_FOUND":   { [[ASE_DOM_COIN, 3]] };
    case "AMBUSH":       { [[ASE_DOM_ASYM, 8]] };
    case "EXPLOSIVE":    { [[ASE_DOM_ASYM, 6]] };
    case "QUIET_KILL":   { [[ASE_DOM_ASYM, 1]] };
    default              { [] };
};
if (_adds isEqualTo []) exitWith {};

private _gain = missionNamespace getVariable ["A3U_ASE_domainGain", 1];
private _scores = _region get "domains";
{
    _x params ["_d", "_w"];
    _scores set [_d, (((_scores select _d) + _w * _sev * _gain) max 0) min 100];
} forEach _adds;
