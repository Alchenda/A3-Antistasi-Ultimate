#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_rungQRF
    Ladder rungs 2-4: a land QRF sized by vehicle count through upstream createSupport, so base
    selection, spawning, resource charging and spend tracking are all upstream's.
    Environment: server, scheduled.

    Params:  0 _side <SIDE>  1 _pos <POS2D>  2 _vehCount <NUMBER 1..3>  3 _allowAir <BOOL> QRFAIR fallback
    Returns: <STRING> support name, "" on failure
*/

params ["_side", "_pos", "_vehCount", "_allowAir"];

// createSupport "QRFLAND" sizes the force as min(3, ceil(maxSpend / A3A_balanceVehicleCost)).
private _maxSpend = _vehCount * (missionNamespace getVariable ["A3A_balanceVehicleCost", 110]);
private _name = ["QRFLAND", _side, _pos, _maxSpend, objNull, _pos, 0.3] call A3A_fnc_createSupport;
if (_name isEqualTo "" && { _allowAir }) then {
    _name = ["QRFAIR", _side, _pos, _maxSpend, objNull, _pos, 0.3] call A3A_fnc_createSupport;
};
_name
