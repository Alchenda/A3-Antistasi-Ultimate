#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_dispatch
    Executes a reserved ladder rung through existing upstream mechanisms (DESIGN.md 5.3).
    Environment: server, scheduled (createSupport waits on the upstream support lock).

      rung 1  police car to the incident             A3U_ASE_fnc_rungPolice
      rung 2  light patrol: 1-vehicle land QRF       createSupport "QRFLAND"
      rung 3  heavy QRF: 2 vehicles, air fallback     createSupport "QRFLAND" -> "QRFAIR"
      rung 4  combined arms: 3-vehicle QRF + one AREA support (MORTAR -> ARTILLERY -> HOWITZER)

    If a rung's mechanism fails, ASE steps down one rung (4 -> 3 -> 2). Rung 2 never steps down
    to police: police only answer town incidents. Spends go through createSupport, so the global
    defence pool, A3A_supportSpends and A3A_supportStrikes are updated exactly as for upstream
    supports.

    Params:  0 _entry  <ARRAY> activeResponses entry from A3U_ASE_fnc_reserveResponse
             1 _record <ARRAY> incident record
    Raises ASE_EVENT_RESPONSE with [entry, success].
*/

params ["_entry", "_record"];
_entry params ["_id", "_rung", "_regionId", "_side", "_pos"];

private _vehCost = missionNamespace getVariable ["A3A_balanceVehicleCost", 110];
private _ref = "";
private _r = _rung;

while { _r >= 1 && { _ref isEqualTo "" } } do {
    _ref = switch (_r) do {
        case 1: { [_side, _pos, round (_vehCost * (ASE_RUNG_COSTMUL select 1)), ASE_RUNG_DURATION select 1] call A3U_ASE_fnc_rungPolice };
        case 2: { [_side, _pos, 1, false] call A3U_ASE_fnc_rungQRF };
        case 3: { [_side, _pos, 2, true] call A3U_ASE_fnc_rungQRF };
        case 4: {
            private _qrf = [_side, _pos, 3, true] call A3U_ASE_fnc_rungQRF;
            if (_qrf isEqualTo "") then { "" } else {
                private _area = [_side, _pos] call A3U_ASE_fnc_rungArea;
                [_qrf, _qrf + "+" + _area] select (_area isNotEqualTo "")
            }
        };
        default { "" };
    };
    if (_ref isEqualTo "") then {
        Info_3("ASE ladder: rung %1 mechanism unavailable for %2 near %3 - stepping down",_r,_side,_pos);
        _r = if (_r == 2) then { 0 } else { _r - 1 };
    };
};

// The spend is now in A3A_supportSpends: charge it to the ledger and release the hold.
_entry set [7, 0];
if (ASE_FLAG("A3U_ASE_budgets")) then { call A3U_ASE_fnc_budgetSync };

private _active = ASE_STATE getOrDefault ["activeResponses", []];
private _success = _ref isNotEqualTo "";
if (_success) then {
    _entry set [1, _r];
    _entry set [5, _ref];
    Info_5("ASE response #%1: rung %2 (%3) for %4 in region %5",_id,_r,_ref,_record select 1,_regionId);
} else {
    // Nothing could be sent: free the slot (the cooldown stays, so ASE does not retry every kill).
    private _idx = _active find _entry;
    if (_idx != -1) then { _active deleteAt _idx };
    Info_3("ASE response #%1 for %2 in region %3: no mechanism available - logged only",_id,_record select 1,_regionId);
};

[ASE_EVENT_RESPONSE, [_entry, _success]] call A3U_ASE_fnc_raise;
