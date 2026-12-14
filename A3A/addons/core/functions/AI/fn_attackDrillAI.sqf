#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
#pragma hemtt ignore_variables ["_thisScript"]

private _groupX = _this;
if !(isNil {_groupX getVariable "A3A_AIScriptHandle"}) exitWith {};			// hmm
_groupX setVariable ["A3A_AIScriptHandle", _thisScript];

_objectivesX = _groupX call A3A_fnc_enemyList;
_groupX setVariable ["objectivesX",_objectivesX];
_groupX setVariable ["taskX","Patrol"];
private _sideX = side _groupX;
private _friendlies = if ((_sideX == Occupants) or (_sideX == teamPlayer)) then {[_sideX,civilian]} else {[_sideX]};
_mortarsX = [];
_mgs = [];
_movable = [leader _groupX];
_baseOfFire = [leader _groupX];
_flankers = [];

{
if (alive _x) then
	{
	_result = _x call A3A_fnc_typeOfSoldier;
	_x setVariable ["maneuvering",false];
	if (_result == "Normal") then
		{
		_movable pushBack _x;
		_flankers pushBack _x;
		}
	else
		{
		if (_result == "StaticMortar") then
			{
			_mortarsX pushBack _x;
			}
		else
			{
			if (_result == "StaticGunner") then
				{
				_mgs pushBack _x;
				};
			_movable pushBack _x;
			_baseOfFire pushBack _x;
			};
		};
	};
} forEach (units _groupX);

if (count _mortarsX == 1) then
	{
	_mortarsX append ((units _groupX) select {_x getVariable ["typeOfSoldier",""] == "StaticBase"});
	if (count _mortarsX > 1) then
		{
		_mortarsX spawn A3A_fnc_staticMGDrill;
		}
	else
		{
		_movable pushBack (_mortarsX select 0);
		_flankers pushBack (_mortarsX select 0);
		};
	};
if (count _mgs == 1) then
	{
	_mgs append ((units _groupX) select {_x getVariable ["typeOfSoldier",""] == "StaticBase"});
	if (count _mgs == 2) then
		{
		_mgs spawn A3A_fnc_staticMGDrill;
		}
	else
		{
		_movable pushBack (_mgs select 0);
		_flankers pushBack (_mgs select 0);
		};
	};

_groupX setVariable ["movable",_movable];
_groupX setVariable ["baseOfFire",_baseOfFire];
_groupX setVariable ["flankers",_flankers];
if (side _groupX == teamPlayer) then {_groupX setVariable ["autoRearmed",time + 300]};
{
if (!isNull objectParent _x) then
	{
	if !(vehicle _x isKindOf "Air") then
		{
		if ((assignedVehicleRole _x) select 0 == "Cargo") then
			{
			if (isNull(_groupX getVariable ["transporte",objNull])) then {_groupX setVariable ["transporte",vehicle _x]};
			};
		};
	};
} forEach units _groupX;

while {true} do
	{
	if !(isPlayer (leader _groupX)) then
		{
		_movable = _movable select {[_x] call A3A_fnc_canFight};
		_baseOfFire = _baseOfFire select {[_x] call A3A_fnc_canFight};
		_flankers = _flankers select {[_x] call A3A_fnc_canFight};
		_objectivesX = _groupX call A3A_fnc_enemyList;
		_groupX setVariable ["objectivesX",_objectivesX];
		if (_objectivesX isNotEqualTo []) then
			{
			sleep 1;	// P3: yield so combat path does not busy-loop (calm/no-enemy path keeps its own sleep 30)
			private _air = objNull;
			private _tank = objNull;
			{
				_eny = assignedVehicle (_x select 4);
				if (_eny isKindOf "Tank" and canFire _eny and count (weapons _eny) > 1) exitWith { _tank = _eny };
				if (_eny isKindOf "Air" and canFire _eny and count (weapons _eny) > 1) exitWith { _air = _eny };
			} forEach _objectivesX;
			_LeaderX = leader _groupX;
			// P3: cache cross-group friendly list with a short TTL; recompute only when stale.
			// Share radius shrunk from distanceSPWN/2 to distanceSPWN/4. Reveal semantics preserved below.
			_allNearFriends = _groupX getVariable ["A3A_nearFriendsCache", []];
			if (time > (_groupX getVariable ["A3A_nearFriendsCacheTime", -1])) then
				{
				_allNearFriends = units side _groupX inAreaArray [getPosATL _LeaderX, distanceSPWN/4, distanceSPWN/4];
				_groupX setVariable ["A3A_nearFriendsCache", _allNearFriends];
				_groupX setVariable ["A3A_nearFriendsCacheTime", time + 7];
				};
			{
			_unit = _x;
			{
			_objectiveX = _x select 4;
			if (_LeaderX knowsAbout _objectiveX >= 1.4) then
				{
				_know = _unit knowsAbout _objectiveX;
				if (_know < 1.2) then {_unit reveal [_objectiveX,(_know + 0.2)]};
				};
			} forEach _objectivesX;
			} forEach (_allNearFriends select {_x == leader _x}) - [_LeaderX];
			_numNearFriends = count _allNearFriends;
			_numObjectives = count _objectivesX;
			_taskX = _groupX getVariable ["taskX","Patrol"];
			_nearX = _groupX call A3A_fnc_nearEnemy;
			// #6: search memory - record last-known contact position/time whenever we have a live contact
			if !(isNull _nearX) then
				{
				_groupX setVariable ["A3A_lastContactPos", getPosATL _nearX];
				_groupX setVariable ["A3A_lastContactTime", time];
				};
			// #4: focus fire - concentrate the group on the highest-priority target once per tick
			if (missionNamespace getVariable ["A3U_tacticalAI_focusFire", true]) then
				{
				[_groupX, _objectivesX] call A3A_fnc_focusFire;
				};
			// Radio net (docs/TACTICAL_BRAIN.md): QRF/assault groups report their contacts too (throttled inside)
			if (missionNamespace getVariable ["A3U_tacticalAI_radio", true]) then
				{
				[_groupX] call A3A_fnc_tacRadioReport;
				};
			_soldiers = ((units _groupX) select {[_x] call A3A_fnc_canFight}) - [_groupX getVariable ["mortarX",objNull]];
			_numSoldiers = count _soldiers;

			// Support calls may work here, but disabled for now
			if !(isNull _air) then
			{
                //[_groupX, _air] spawn A3A_fnc_callForSupport;
				_groupX setVariable ["taskX","Hide"];
				_taskX = "Hide";
			};
			if !(isNull _tank) then
			{
                //[_groupX, _tank] spawn A3A_fnc_callForSupport;
				_groupX setVariable ["taskX","Hide"];
				_taskX = "Hide";
			};
			if (_numObjectives > 2 * _numNearFriends and !isNull _nearX) then
			{
                //[_groupX, _nearX] spawn A3A_fnc_callForSupport;
				_groupX setVariable ["taskX","Hide"];
				_taskX = "Hide";
			};

			_transporte = _groupX getVariable ["transporte",objNull];
			if (isNull(_groupX getVariable ["transporte",objNull])) then
				{
				_exit = false;
				{
				_veh = vehicle _x;
				if (_veh != _x) then
					{
					if !(_veh isKindOf "Air") then
						{
						if ((assignedVehicleRole _x) select 0 == "Cargo") then
							{
							_groupX setVariable ["transporte",_veh];
							_transporte = _veh;
							_exit = true;
							};
						};
					};
				if (_exit) exitWith {};
				} forEach units _groupX;
				};
			if !(isNull(_transporte)) then
				{
				if !(_transporte isKindOf "Tank") then
					{
					_driver = driver (_transporte);
					if !(isNull _driver) then
						{
						[_driver]  allowGetIn false;
						};
					};
				(units _groupX select {(assignedVehicleRole _x) select 0 == "Cargo"}) allowGetIn false;
				};

			if (_taskX == "Patrol") then
				{
				if ((_nearX distance _LeaderX < 150) and !(isNull _nearX)) then
					{
					_groupX setVariable ["taskX","Assault"];
					_taskX = "Assault";
					}
				};

			if (_taskX == "Assault") then
				{
				if (_nearX distance _LeaderX < 50) then
					{
					_groupX setVariable ["taskX","AssaultClose"];
					_taskX = "AssaultClose";
					}
				else
					{
					if (_nearX distance _LeaderX > 150) then
						{
						// #6: search memory - on lost contact, sweep the last-known position before dropping to Patrol
						if ((missionNamespace getVariable ["A3U_tacticalAI_searchSweep", true]) and {isNull _nearX} and {time < ((_groupX getVariable ["A3A_lastContactTime", -1e9]) + (missionNamespace getVariable ["A3U_search_memory", 45]))}) then
							{
							_groupX setVariable ["taskX","Search"];
							_groupX setVariable ["A3A_searchStart", time];
							_taskX = "Search";
							}
						else
							{
							_groupX setVariable ["taskX","Patrol"];
							};
						}
					else
						{
						if !(isNull _nearX) then
							{
							{
							[_x,_nearX] call A3A_fnc_suppressingFire;
							} forEach _baseOfFire select {(_x getVariable ["typeOfSoldier",""] == "MGMan") or (_x getVariable ["typeOfSoldier",""] == "StaticGunner")};

							// #5: cover advance - under base-of-fire, bound the non-BoF riflemen forward via cover
							if (missionNamespace getVariable ["A3U_tacticalAI_coverAdvance", true]) then
								{
								private _bounders = _movable select {alive _x and {!(_x getVariable ["maneuvering",false])} and {isNull objectParent _x} and {!(_x in _baseOfFire)}};
								if (_bounders isNotEqualTo []) then {[_bounders, _nearX] spawn A3A_fnc_boundToCover};
								};

							if (sunOrMoon < 1) then
								{
									private _noNvgIndex = (units _groupX) findIf { private _currentHMD = hmd _x; _currentHMD == "" || {_currentHMD in dummyNVGs}};	
									if (_noNvgIndex != -1) then {
										if (([_LeaderX] call A3A_fnc_canFight) and (primaryWeapon _LeaderX in allGrenadeLaunchers)) then {
											[_LeaderX, _sideX, _nearX] call A3A_fnc_useFlares
										} else {
											{
												[_x,_nearX] call A3A_fnc_suppressingFire;
											} forEach _baseOfFire select {(_x getVariable ["typeOfSoldier",""] == "Normal") and (count (getArray (configFile >> "CfgWeapons" >> primaryWeapon _x >> "muzzles")) == 2)};
										};
									};
								};
							};
						};
					};
				};

			if (_taskX == "AssaultClose") then
				{
				if (_nearX distance _LeaderX > 150) then
					{
					// #6: search memory - on lost contact, sweep the last-known position before dropping to Patrol
					if ((missionNamespace getVariable ["A3U_tacticalAI_searchSweep", true]) and {isNull _nearX} and {time < ((_groupX getVariable ["A3A_lastContactTime", -1e9]) + (missionNamespace getVariable ["A3U_search_memory", 45]))}) then
						{
						_groupX setVariable ["taskX","Search"];
						_groupX setVariable ["A3A_searchStart", time];
						_taskX = "Search";
						}
					else
						{
						_groupX setVariable ["taskX","Patrol"];
						};
					}
				else
					{
					if (_nearX distance _LeaderX > 50) then
						{
						_groupX setVariable ["taskX","Assault"];
						}
					else
						{
						if !(isNull _nearX) then
							{
							_flankers = _flankers select {!(_x getVariable ["maneuvering",false])};
							if (_flankers isNotEqualTo []) then
								{
								{
								[_x,_x,_nearX] spawn A3A_fnc_chargeWithSmoke;
								} forEach (_baseOfFire select {(_x getVariable ["typeOfSoldier",""] == "Normal")});
								if ([getPosASL _nearX] call A3A_fnc_isBuildingPosition) then
									{
									_engineerX = objNull;
									_building = nearestBuilding _nearX;
									if !(_building getVariable ["assaulted",false]) then
										{
										{
										if ((_x call A3A_fnc_typeOfSoldier == "Engineer") and {_x != leader _x} and {!(_x getVariable ["maneuvering",true])} and {_x distance _nearX < 50}) exitWith {_engineerX = _x};
										} forEach _baseOfFire;
										if !(isNull _engineerX) then
											{
											[_engineerX,_nearX,_building] spawn A3A_fnc_destroyBuilding;
											}
										else
											{
											// #2: building clear - use the dedicated clear/occupy drill when enabled, else the legacy assault
											if (missionNamespace getVariable ["A3U_tacticalAI_buildingClear", true]) then
												{
												[_flankers,_nearX,_building] spawn A3A_fnc_clearBuilding;
												}
											else
												{
												[[_flankers,_nearX] call BIS_fnc_nearestPosition,_nearX,_building] spawn A3A_fnc_assaultBuilding;
												};
											};
										};
									// #3: tactical grenade - frag a building/cover target when no friendly clear team is inside
									if ((missionNamespace getVariable ["A3U_tacticalAI_grenades", true]) and {!(_building getVariable ["assaulted",false])} and {random 1 < (missionNamespace getVariable ["A3U_grenade_chance", 0.3])}) then
										{
										private _gMin = missionNamespace getVariable ["A3U_grenade_minRange", 12];
										private _gMax = missionNamespace getVariable ["A3U_grenade_maxRange", 35];
										private _candidates = (_baseOfFire + _flankers) select {alive _x and {isNull objectParent _x} and {(_x distance _nearX) >= _gMin} and {(_x distance _nearX) <= _gMax} and {time >= (_x getVariable ["A3A_grenadeCd", 0])}};
										if (_candidates isNotEqualTo []) then
											{
											private _thrower = _candidates select 0;
											_thrower setVariable ["A3A_grenadeCd", time + (missionNamespace getVariable ["A3U_grenade_cooldown", 25])];
											[_thrower, getPosATL _nearX] call A3A_fnc_tacticalGrenade;
											};
										};
									}
								else
									{
									// S5: flank gate - hold the flank when the group is too suppressed to press it.
									private _doFlankS5 = true;
									if (missionNamespace getVariable ["A3U_tacticalAI_suppression", true]) then
										{
										private _conf = [_groupX] call A3A_fnc_groupConfidence;
										private _flankThr = missionNamespace getVariable ["A3U_supp_flankThreshold", 0.5];
										private _pfx = (leader _groupX) getVariable ["unitPrefix", ""];
										if (_pfx in ["SF", "elite"]) then {_flankThr = _flankThr * 0.5};	// T2: press the attack even while somewhat suppressed
										if (_conf < _flankThr) then {_doFlankS5 = false};	// too suppressed this tick; hold / let base-of-fire + hide logic handle it
										};
									if (_doFlankS5) then
										{
										[_flankers,_nearX,_baseOfFire] spawn A3A_fnc_doFlank;
										};
									};
								};
							};
						};
					};
				};

			// T4: a suppressed group near a building pulls its non-MG riflemen in for cover/elevation.
			if ((_taskX == "Assault" or {_taskX == "AssaultClose"}) and {missionNamespace getVariable ["A3U_tacticalAI_buildingCover", true]} and {missionNamespace getVariable ["A3U_tacticalAI_suppression", true]}) then
				{
				if ((([_groupX] call A3A_fnc_groupConfidence) < (missionNamespace getVariable ["A3U_buildingCover_confThreshold", 0.45])) and {time >= (_groupX getVariable ["A3A_buildingCoverCd", 0])}) then
					{
					private _bldIdx = (nearestTerrainObjects [_LeaderX, ["House"], (missionNamespace getVariable ["A3U_buildingCover_radius", 45])]) findIf {(_x buildingPos -1) isNotEqualTo []};
					if (_bldIdx != -1) then
						{
						_groupX setVariable ["A3A_buildingCoverCd", time + (missionNamespace getVariable ["A3U_buildingCover_cooldown", 60])];
						private _toCover = _movable select {alive _x and {!(_x getVariable ["maneuvering", false])} and {isNull objectParent _x} and {!(_x in _baseOfFire)}};
						if (_toCover isNotEqualTo []) then {_toCover spawn A3A_fnc_hideInBuilding};
						};
					};
				};
			
			// #6: Search - after losing contact, sweep the last-known position before giving up
			if (_taskX == "Search") then
				{
				if !(isNull _nearX) then
					{
					// re-contact: resume the assault
					_groupX setVariable ["taskX","Assault"];
					_taskX = "Assault";
					}
				else
					{
					if (time > ((_groupX getVariable ["A3A_searchStart", time]) + (missionNamespace getVariable ["A3U_search_duration", 60]))) then
						{
						// sweep window expired: give up and return to patrol
						_groupX setVariable ["taskX","Patrol"];
						_taskX = "Patrol";
						}
					else
						{
						private _searchPos = _groupX getVariable ["A3A_lastContactPos", []];
						if (_searchPos isNotEqualTo []) then
							{
							_groupX setCombatMode "YELLOW";
							_groupX setBehaviour "COMBAT";
							{
							_x doMove _searchPos;
							} forEach (_movable select {alive _x and {!(_x getVariable ["maneuvering",false])} and {isNull objectParent _x}});
							};
						};
					};
				};

			if (_taskX == "Hide") then
				{
				if ((isNull _tank) and {isNull _air} and {_numObjectives <= 2*_numNearFriends}) then
					{
					_groupX setVariable ["taskX","Patrol"];
					}
				else
					{
					_movable = _movable select {!(_x getVariable ["maneuvering",false])};
					if ((missionNamespace getVariable ["A3U_tacticalAI_withdraw", true]) and {missionNamespace getVariable ["A3U_tacticalAI_suppression", true]} and {([_groupX] call A3A_fnc_groupConfidence) < (missionNamespace getVariable ["A3U_withdraw_confThreshold", 0.2])} and {!(_groupX getVariable ["A3A_withdrawing", false])} and {time >= (_groupX getVariable ["A3A_withdrawCd", 0])}) then
						{
						_groupX setVariable ["A3A_withdrawCd", time + (missionNamespace getVariable ["A3U_withdraw_minInterval", 120])];
						[_groupX] spawn A3A_fnc_fightingWithdrawal;
						}
					else
						{
						_movable spawn A3A_fnc_hideInBuilding;
						};
					};
				};
			}
		else
			{
			if (_groupX getVariable ["taskX","Patrol"] != "Patrol") then
				{
				if (_groupX getVariable ["taskX","Patrol"] == "Hide") then {_groupX call A3A_fnc_recallGroup};
				_groupX setVariable ["taskX","Patrol"];
				};
			if (side _groupX == teamPlayer) then
				{
				if (time >= _groupX getVariable ["autoRearm",time]) then
					{
					_groupX setVariable ["autoRearm",time + 120];
					{[_x] spawn A3A_fnc_autoRearm; sleep 1} forEach (_movable select {!(_x getVariable ["maneuvering",false])});
					};
				};
			if (!isNull(_groupX getVariable ["transporte",objNull]) and !(_groupX getVariable ["A3A_forceDismount",false])) then
				{
				(units _groupX select {isNull objectParent _x}) allowGetIn true;
				};
			};
		sleep 30;
		_movable =  (_groupX getVariable ["movable",[]]) select {alive _x};
		if ((_movable isEqualTo []) or (isNull _groupX)) exitWith {};
		_groupX setVariable ["movable",_movable];
		_baseOfFire = (_groupX getVariable ["baseOfFire",[]]) select {alive _x};
		_groupX setVariable ["baseOfFire",_baseOfFire];
		_flankers = (_groupX getVariable ["flankers",[]]) select {alive _x};
		_groupX setVariable ["flankers",_flankers];
		};
	};
