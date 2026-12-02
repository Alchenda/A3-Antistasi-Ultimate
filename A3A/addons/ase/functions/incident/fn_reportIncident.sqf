#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_reportIncident
    THE single entry point for ASE incidents (DESIGN.md 5.1). Any machine may call it: off the
    server it forwards itself with remoteExecCall. No-op while ASE is off or not initialised.

    Params:
      0 _type     <STRING> incident type, see A3U_ASE_fnc_incidentTypes
      1 _pos      <ARRAY> position (2D or 3D)
      2 _side     <SIDE> the enemy side the incident is about (Occupants / Invaders)
      3 _sev      <NUMBER> severity, clamped to 0..5 (1 = one ordinary event)
      4 _source   <STRING> optional origin tag for logs ("kill", "markerChange", "debug", ...)
      5 _dispatch <BOOL> optional, default true: false records the incident without running
                  the response ladder (used for detector sub-incidents that share a kill)

    Returns: <ARRAY> the stored record [time, type, pos2D, side, sev, value, regionId, source],
             or [] if rejected. Raises ASE_EVENT_INCIDENT with [record].

    Debug console (LOCAL EXEC, forwards itself to the server):
        ["KILL_VEH", getPosATL player, Occupants, 2, "debug"] call A3U_ASE_fnc_reportIncident;
*/

if (!isServer) exitWith { _this remoteExecCall ["A3U_ASE_fnc_reportIncident", 2]; [] };
if (!ASE_MASTER || { !ASE_READY }) exitWith { [] };

params [["_type", "", [""]], ["_pos", [], [[]]], ["_side", sideUnknown, [sideUnknown]], ["_sev", 1, [0]], ["_source", "", [""]], ["_dispatch", true, [true]], ["_origin", [], [[]]]];

private _types = call A3U_ASE_fnc_incidentTypes;
if !(_type in _types) exitWith { Warning_1("ASE: unknown incident type %1 ignored",_type); [] };
if (count _pos < 2 || { !((_pos select 0) isEqualType 0) } || { !((_pos select 1) isEqualType 0) }) exitWith { Warning_1("ASE: incident %1 with bad position ignored",_type); [] };
if !(_side in [Occupants, Invaders]) exitWith { ASE_LOG_2("ASE: incident %1 for side %2 ignored (not an enemy faction)",_type,_side); [] };
if !(finite _sev) then { _sev = 1 };
_sev = (_sev max 0) min 5;

private _state = ASE_STATE;
private _pos2D = [_pos select 0, _pos select 1];
private _regionId = [_pos2D] call A3U_ASE_fnc_regionOf;
private _value = (_types get _type) select 0;
private _origin2D = if (count _origin >= 2) then { [_origin select 0, _origin select 1] } else { [] };
private _record = [serverTime, _type, _pos2D, _side, _sev, _value, _regionId, _source, _origin2D];

private _incidents = _state get "incidents";
_incidents pushBack _record;
if (count _incidents > ASE_INCIDENT_CAP) then { _incidents deleteAt 0 };

ASE_LOG_4("ASE incident %1 sev %2 region %3 source %4",_type,_sev toFixed 2,_regionId,_source);
[_record] call A3U_ASE_fnc_heatAdd;
[_record] call A3U_ASE_fnc_domainAdd;
[ASE_EVENT_INCIDENT, [_record]] call A3U_ASE_fnc_raise;

if (_dispatch && { ASE_FLAG("A3U_ASE_ladder") }) then {
    // charge spends made since the last tick, so the planner sees the current ledgers
    if (ASE_FLAG("A3U_ASE_budgets")) then { call A3U_ASE_fnc_budgetSync };
    private _plan = [_record] call A3U_ASE_fnc_planResponse;
    // Rung 5 (HQ raid) is instantaneous and adds to the local response: apply it, then re-plan.
    if ((_plan select 0) == 5) then {
        [_record] call A3U_ASE_fnc_rungHQRaid;
        _plan = [_record] call A3U_ASE_fnc_planResponse;
    };
    _plan params ["_rung", "_score", "_reason", "_options"];
    if (_rung > 0) then {
        private _entry = [_record, _rung, (_options select 0) select 1] call A3U_ASE_fnc_reserveResponse;
        // the LLM advisor may re-choose among the legal options (Phase 8); otherwise dispatch now
        if !([_record, _options, _rung, _entry] call A3U_ASE_fnc_llmRequest) then { [_entry, _record] spawn A3U_ASE_fnc_dispatch };
    } else {
        ASE_LOG_3("ASE ladder: %1 -> no response (score %2; %3)",_type,_score toFixed 2,_reason);
    };
};

// doctrine effects that answer this incident (Air L2/L3, COIN L1, Asym L1/L3)
[_record] call A3U_ASE_fnc_doctrineReact;

_record
