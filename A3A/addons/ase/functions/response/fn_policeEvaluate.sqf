#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_policeEvaluate
    Server judgement of a police sweep (DESIGN.md 5.7). Sent every 20 s by A3U_ASE_fnc_policeRoutine
    from the police group's owner, which does the knowsAbout / casualty checks locally (D-10).

    Escalates once per sweep when any of these hold:
      found      a police unit knowsAbout > 1.5 on a rebel within 200 m (owner-side)
      lost       a police unit was lost (owner-side)
      evidence   2 x (BODY_FOUND + QUIET_KILL) + other same-side incidents within 300 m in the last
                 30 min >= A3U_ASE_evidenceThreshold (server-side, from the incident buffer)
    Escalation = a rung 3 response at the sweep position (A3U_ASE_fnc_policeEscalate) and HEAT +5.
    A final report with nothing found: HEAT -5 ("all quiet"), sweep closed.

    Params: 0 name  1 side  2 pos  3 found <BOOL>  4 lost <BOOL>  5 final <BOOL>
    Returns: <STRING> "escalated", "quiet", "continue" or "closed"
*/

params ["_name", "_side", "_pos", ["_found", false], ["_lost", false], ["_final", false]];
if (!isServer) exitWith { _this remoteExecCall ["A3U_ASE_fnc_policeEvaluate", 2]; "" };
if (!ASE_READY) exitWith { "closed" };

private _state = ASE_STATE;
private _sweeps = _state get "policeSweeps";
if ((_sweeps getOrDefault [_name, ""]) isNotEqualTo "") exitWith { "closed" };

private _now = serverTime;
private _evidence = 0;
{
    _x params ["_it", "_type", "_ipos", "_iside"];
    if (_iside == _side && { _it > _now - 1800 } && { _ipos distance2D _pos < 300 }) then {
        _evidence = _evidence + ([1, 2] select (_type in ["BODY_FOUND", "QUIET_KILL"]));
    };
} forEach (_state get "incidents");
private _evidenceHit = _evidence >= (missionNamespace getVariable ["A3U_ASE_evidenceThreshold", 3]);

private _fnc_heat = {
    params ["_delta"];
    if (!ASE_FLAG("A3U_ASE_heat")) exitWith {};
    private _rid = [_pos] call A3U_ASE_fnc_regionOf;
    private _region = (_state get "regions") getOrDefault [_rid, createHashMap];
    if !("heat" in _region) exitWith {};
    _region set ["heat", (((_region get "heat") + _delta) max 0) min 100];
    [_rid, [_region get "heat", _region get "tier"] call A3U_ASE_fnc_heatTierOf, _side] call A3U_ASE_fnc_heatSetTier;
};

if (_found || { _lost } || { _evidenceHit }) exitWith {
    _sweeps set [_name, "escalated"];
    private _why = [["", "rebels found"] select _found, ["", "police lost"] select _lost, ["", format ["evidence %1", _evidence]] select _evidenceHit] select { _x isNotEqualTo "" };
    private _why2 = _why joinString " + ";
    Info_3("ASE police %1: sweep escalates (%2) at %3",_name,_why2,_pos);
    [5] call _fnc_heat;
    [_name, _side, _pos] call A3U_ASE_fnc_policeEscalate;
    "escalated"
};

if (_final) exitWith {
    _sweeps set [_name, "quiet"];
    Info_2("ASE police %1: sweep found nothing at %2 - standing down",_name,_pos);
    [-5] call _fnc_heat;
    "quiet"
};
"continue"
