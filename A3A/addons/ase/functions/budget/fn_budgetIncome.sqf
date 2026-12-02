#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_budgetIncome
    A side's nominal defence income per minute, before upstream's attack/defence shift and pool cap.
    Mirrors the _resRateDef lines of upstream fn_aggressionUpdateLoop.sqf (D-35): aggression
    multiplier x A3A_balanceResourceRate / 10, x0.6 (Occupants) or x0.2 (Invaders) without an airport,
    Invaders also x A3A_invaderBalanceMul / 10 and 0 in gameMode 3.

    Params:  0 _side <SIDE> Occupants or Invaders
    Returns: <NUMBER> resources per minute
*/

params ["_side"];

private _rate = missionNamespace getVariable ["A3A_balanceResourceRate", 0];
private _mode = missionNamespace getVariable ["gameMode", 1];
private _hasAirport = -1 != airportsX findIf { sidesX getVariable [_x, sideUnknown] == _side };

if (_side == Occupants) exitWith {
    private _aggro = missionNamespace getVariable ["aggressionOccupants", 0];
    private _inc = ([1.0 + _aggro / 200, 0.5 + _aggro / 200] select (_mode != 1)) * _rate / 10;
    [_inc * 0.6, _inc] select _hasAirport
};
if (_side != Invaders || { _mode == 3 }) exitWith { 0 };

private _aggro = missionNamespace getVariable ["aggressionInvaders", 0];
private _inc = ([1.0 + _aggro / 200, 0.5 + _aggro / 200] select (_mode != 1)) * ((missionNamespace getVariable ["A3A_invaderBalanceMul", 10]) / 10) * _rate / 10;
[_inc * 0.2, _inc] select _hasAirport
