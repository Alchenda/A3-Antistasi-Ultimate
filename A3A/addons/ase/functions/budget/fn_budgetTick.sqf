#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_budgetTick
    Regional ledger income and caps (DESIGN.md 4.4).

      rel     = w_region,side x regionCount / max(1, wStart_side), at most 2
                (1 = the average region at campaign start, D-36)
      income  = budgetIncome(side) x rel x A3U_ASE_budgetIncomeMul      per minute
      cap     = A3U_ASE_budgetCapMul x budgetIncome(side) x rel x 100   (shape of upstream _maxDef)

    The average region can therefore bank about one full upstream defence pool, and refills at the
    global rate. Regions holding more infrastructure bank more, and stripped regions bank less.
    The ledger never creates resources: every ASE response must also be affordable in the global
    pool, and every real defence spend is charged to its region (A3U_ASE_fnc_budgetSync).

    wStart (saved) is the side's total weight the first time ASE sees the campaign. A side whose
    wStart is still 0 gets it set now, and every one of its ledgers starts at 70% of its cap, where
    spendMul is about 1.0 (D-36). Losing infrastructure lowers a region's share, income and cap;
    a ledger above a lowered cap is cut to it on the next accruing tick.

    Params: 0 _dt <NUMBER> seconds since the previous tick (capped at 120, like HEAT, D-33)
            1 _accrue <BOOL> default true; false only refreshes caps and wStart (used by init,
              so that a loaded ledger is never cut by a cap computed before players join)
*/

params [["_dt", 60], ["_accrue", true]];

private _state = ASE_STATE;
_dt = (_dt max 0) min 120;

(call A3U_ASE_fnc_budgetWeights) params ["_perRegion", "_totals"];
private _wStart = _state get "wStart";
private _incomes = [[Occupants] call A3U_ASE_fnc_budgetIncome, [Invaders] call A3U_ASE_fnc_budgetIncome];
private _incMul = missionNamespace getVariable ["A3U_ASE_budgetIncomeMul", 1];
private _capMul = missionNamespace getVariable ["A3U_ASE_budgetCapMul", 1];

private _nRegions = count (_state get "regions");
private _fresh = [false, false];
{
    if ((_wStart select _x) <= 0 && { (_totals select _x) > 0 }) then {
        _wStart set [_x, _totals select _x];
        _fresh set [_x, true];
        Info_2("ASE budgets: campaign start weight for side index %1 set to %2",_x,_totals select _x);
    };
} forEach [0, 1];

{
    private _w = _perRegion getOrDefault [_x, [0, 0]];
    private _ledger = _y get "budget";
    private _caps = [0, 0];
    private _incs = [0, 0];
    {
        private _share = 2 min ((_w select _x) * _nRegions / ((_wStart select _x) max 1));
        private _cap = _capMul * (_incomes select _x) * _share * 100;
        private _inc = (_incomes select _x) * _share * _incMul;
        _caps set [_x, _cap];
        _incs set [_x, _inc];
        call {
            if (_fresh select _x) exitWith { _ledger set [_x, 0.7 * _cap] };
            if (_accrue) exitWith { _ledger set [_x, (((_ledger select _x) + _inc * _dt / 60) min _cap) max 0] };
        };
    } forEach [0, 1];
    _y set ["budgetCap", _caps];
    _y set ["budgetIncome", _incs];
    _y set ["budgetWeight", _w];
} forEach (_state get "regions");
