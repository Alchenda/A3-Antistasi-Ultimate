#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_isQuietKill
    Was this an unwitnessed suppressed kill? (DESIGN.md 5.2). Runs on the victim's owner (server
    or HC) inside the fn_enemyUnitKilledEH ASE hook, where the killer and witnesses are judged
    with the owner's own view of the world.

    True when ALL hold:
      1. the victim is an armed Occupant/Invader soldier, not a rival (a surrendered or unarmed
         victim keeps the upstream reaction: executions are never quiet, D-42)
      2. the killer is a rebel on foot
      3. the killer's current weapon carries a muzzle device whose
         CfgWeapons >> muzzle >> ItemInfo >> AmmoCoef >> audibleFire <= A3U_ASE_suppressedAudible;
         without AmmoCoef, the fork's ItemInfo type 101 test (fn_initClient) is the fallback
      4. no other living unit of the victim's side within A3U_ASE_noticeRadius has line of sight
         (checkVisibility > 0.3) to the victim or to the killer

    Params:  0 _victim <OBJECT>  1 _killer <OBJECT>
    Returns: <BOOL>
*/

params ["_victim", "_killer"];

if (isNull _killer || { _killer == _victim }) exitWith { false };
private _vSide = side group _victim;
if !(_vSide in [Occupants, Invaders]) exitWith { false };
if (_victim getVariable ["isRival", false]) exitWith { false };
if (count weapons _victim < 1) exitWith { false };
if (side group _killer != teamPlayer || { !isNull objectParent _killer } || { !(_killer isKindOf "CAManBase") }) exitWith { false };

private _weapon = currentWeapon _killer;
if (_weapon isEqualTo "") exitWith { false };
private _muzzleItem = (_killer weaponAccessories _weapon) param [0, ""];
if (_muzzleItem isEqualTo "") exitWith { false };
private _itemInfo = configFile >> "CfgWeapons" >> _muzzleItem >> "ItemInfo";
private _audibleCfg = _itemInfo >> "AmmoCoef" >> "audibleFire";
private _suppressed = if (isNumber _audibleCfg) then {
    getNumber _audibleCfg <= (missionNamespace getVariable ["A3U_ASE_suppressedAudible", 0.3])
} else {
    getNumber (_itemInfo >> "type") == 101
};
if (!_suppressed) exitWith { false };

private _radius = missionNamespace getVariable ["A3U_ASE_noticeRadius", 35];
private _victimEye = (getPosASL _victim) vectorAdd [0, 0, 0.5];
private _killerEye = eyePos _killer;
private _witness = (units _vSide inAreaArray [getPosATL _victim, _radius, _radius]) findIf {
    _x != _victim && { alive _x } && { !(_x getVariable ["incapacitated", false]) } && {
        private _eye = eyePos _x;
        ([_x, "VIEW", _victim] checkVisibility [_eye, _victimEye]) > 0.3
        || { ([_x, "VIEW", _killer] checkVisibility [_eye, _killerEye]) > 0.3 }
    }
};
_witness == -1
