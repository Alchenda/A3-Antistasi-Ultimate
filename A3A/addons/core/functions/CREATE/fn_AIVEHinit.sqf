/*
	Installs various damage/smoke/kill/capture logic for vehicles
	Will set and modify the "originalSide" and "ownerSide" variables on the vehicle indicating side ownership
	If a rebel enters a vehicle, it will be switched to rebel side and added to vehDespawner

	Params:
	1. Object: Vehicle object
	2. Side: Side ownership for vehicle
	3. String: (Optional) Resource pool for vehicle
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_veh", "_side", "_resPool", ["_excludeTrails", false]];

if (isNil "_veh") exitWith {};

[_veh] call FUNCMAIN(preparePostMortem);

// Not a crewed vehicle, nothing to do here
if (fullCrew [_veh, "", true] isEqualTo []) exitWith {
	// buyable item, use initObject. Happens on game loading at the moment
	if (typeOf _veh in A3A_utilityItemHM) then { _veh call A3A_fnc_initObject };
};

private _hasRadar = getNumber(configOf _veh >> "radarType") in [2, 4];
_veh setVehicleRadar (parseNumber _hasRadar);
// Only radar-equipped vehicles may receive datalinked (remote) targets. Previously every vehicle
// received them, so a single radar contact was shared across the whole map and AA with no line of
// sight could slew straight onto a player aircraft from across the AO. Now an enemy launcher needs
// either its own radar or its own eyes. Player-side keeps full datalink so your own sensor sharing
// is unaffected. See docs/ARCHITECTURE.md (system 2).
_veh setVehicleReceiveRemoteTargets (_hasRadar || _side == teamPlayer);
_veh setVehicleReportRemoteTargets true;
_veh setVehicleReportOwnPosition true;

// Friendly aircraft missile defence. Attached here - BEFORE the already-initialised early-exit below, and
// keyed on isKindOf "Air" rather than faction vehicle-list membership - so EVERY teamPlayer aircraft gets
// it, including captured, pre-placed, re-initialised, or non-faction-listed airframes that the old
// placement (deep in the first-init-only air branch) silently skipped. Idempotent via A3U_airDefenceInit.
// Runs where the vehicle is local (player client or owning HC). Tunables: fn_initVarUltimate.sqf (A3U_air*).
if (_side == teamPlayer && {_veh isKindOf "Air"} && {!(_veh getVariable ["A3U_airDefenceInit", false])}) then {
	_veh setVariable ["A3U_airDefenceInit", true];

	// Look-down defeat (automatic, independent of countermeasures): hugging the deck below
	// A3U_airJetLockBreakAlt breaks a jet-fired missile's lock via terrain/ground clutter.
	_veh addEventHandler ["IncomingMissile", {
		params ["_veh", "_ammo", "_firedBy"];
		private _breakAlt = missionNamespace getVariable ["A3U_airJetLockBreakAlt", 50];
		if (_breakAlt > 0 && {!isNull _firedBy} && {_firedBy isKindOf "Plane"} && {((getPosATL _veh) select 2) < _breakAlt}) then {
			[_veh] spawn A3A_fnc_decoyIncomingMissile;
		};
	}];

	// Countermeasure-driven decoy: the active missile defeat fires only when the aircraft actually
	// ejects a flare/chaff round - detected by launcher, ammo class, or ammo name, so vanilla and
	// modded countermeasures all count. Each deployment rolls A3U_airFlareDecoyChance; on success the
	// inbound missile is steered off. Fires for AI pilots too (they pop countermeasures when locked).
	// The cooldown (A3U_decoyBurstCooldown) collapses one multi-round burst into a single decoy window.
	_veh addEventHandler ["Fired", {
		params ["_veh", "_weapon", "_muzzle", "_mode", "_ammo"];
		private _ammoL = toLower _ammo;
		private _isCM = _weapon isKindOf ["CMFlareLauncher", configFile >> "CfgWeapons"]
			|| {_weapon isKindOf ["CMDispenserLauncher", configFile >> "CfgWeapons"]}
			|| {_ammo isKindOf ["FlareCore", configFile >> "CfgAmmo"]}
			|| {_ammo isKindOf ["ChaffCore", configFile >> "CfgAmmo"]}
			|| {_ammoL find "flare" >= 0}
			|| {_ammoL find "chaff" >= 0};
		if !(_isCM) exitWith {};
		if ((_veh getVariable ["A3U_decoyCooldown", 0]) > time) exitWith {};   // one decoy window per burst
		_veh setVariable ["A3U_decoyCooldown", time + (missionNamespace getVariable ["A3U_decoyBurstCooldown", 3])];
		if (random 1 <= (missionNamespace getVariable ["A3U_airFlareDecoyChance", 0.9])) then {
			[_veh] spawn A3A_fnc_decoyIncomingMissile;
		};
	}];
};

// Unlimited ammo for rebel-owned SAM launchers (MIM-145 / S-750 and template variants): rebels have no way to
// rearm them. Attached BEFORE the already-initialised early-exit so captured, garaged and re-initialised
// launchers are all covered. The server-side loop only refills while ownerSide == teamPlayer, so enemy
// launchers are unaffected until captured. See fn_SUP_SAMRebelAmmo / A3U_samRebel* in fn_initVarUltimate.sqf.
if (_veh isKindOf "LandVehicle") then {
	private _samKinds = ["SAM_System_03_base_F", "SAM_System_04_base_F", "B_SAM_System_03_F", "O_SAM_System_04_F"];
	{
		private _tmpl = (missionNamespace getVariable [_x, createHashMap]) getOrDefault ["vehicleSam", ""];
		if (_tmpl isEqualType "") then { _tmpl = [_tmpl] };
		_samKinds append (_tmpl select { _x isEqualType "" && { _x != "" } });
	} forEach ["A3A_faction_occ", "A3A_faction_inv"];
	if (_samKinds findIf { _veh isKindOf _x } != -1) then {
		[_veh] remoteExecCall ["A3A_fnc_SUP_SAMRebelAmmo", 2];
	};
};

if !(isNil { _veh getVariable "ownerSide" }) exitWith {
	// vehicle already initialized, just swap side and exit
	[_veh, _side, true] call A3A_fnc_vehKilledOrCaptured;
};

_veh setVariable ["originalSide", _side, true];
_veh setVariable ["ownerSide", _side, true];

if (isNil "_resPool") then { _resPool = "legacy" };
_veh setVariable ["A3A_resPool", _resPool, true];

// this might need moving into a different function later
if (_side == teamPlayer) then {
	clearMagazineCargoGlobal _veh;			// might need an exception on this for vehicle weapon mags?
	clearWeaponCargoGlobal _veh;
	clearItemCargoGlobal _veh;
	clearBackpackCargoGlobal _veh;
} else {
	clearWeaponCargoGlobal _veh;
};

// Sync the vehicle textures if necessary
_veh call A3A_fnc_vehicleTextureSync;

private _typeX = typeOf _veh;
if (_veh isKindOf "Car" or {_veh isKindOf "Tank"}) then {
	// isn't this section basically supposed to be all ground vehicles?
	if (_side isEqualTo teamPlayer) exitWith {};				// arguable
	if (_side isEqualTo civilian && {enableVehicleAutoLockCiv}) exitWith { [_veh, true] call A3U_fnc_setLock};

	if (_typeX in FactionGet(all,"vehiclesArmor")) then { _veh call A3A_fnc_addActionBreachVehicle };

	switch (true) do {
		case (_veh isKindOf "Car"): {
			_veh addEventHandler ["HandleDamage",{if (((_this select 1) find "wheel" != -1) and ((_this select 4=="") or (side (_this select 3) != teamPlayer)) and (!isPlayer driver (_this select 0))) then {0} else {(_this select 2)}}];
			if ({"SmokeLauncher" in (_veh weaponsTurret _x)} count (allTurrets _veh) > 0) then {
				_veh setVariable ["within",true];
				_veh addEventHandler ["GetOut", {private _veh = _this select 0; if (side (_this select 2) != teamPlayer) then {if (_veh getVariable "within") then {_veh setVariable ["within",false];}}}];
				_veh addEventHandler ["GetIn", {private _veh = _this select 0; if (side (_this select 2) != teamPlayer) then {_veh setVariable ["within",true]}}];
			};
		};

		case (_typeX in FactionGet(all,"vehiclesAPCs") + FactionGet(all,"vehiclesIFVs") + FactionGet(all,"vehiclesLightAPCs")): {
			_veh addEventHandler ["HandleDamage",{private _veh = _this select 0; if (!canFire _veh) then {_veh removeEventHandler ["HandleDamage",_thisEventHandler]};if (((_this select 1) find "wheel" != -1) and (_this select 4=="") and (!isPlayer driver (_veh))) then {0;} else {(_this select 2);}}];
			_veh setVariable ["within",true];
			_veh addEventHandler ["GetOut", {private _veh = _this select 0; if (side (_this select 2) != teamPlayer) then {if (_veh getVariable "within") then {_veh setVariable ["within",false];}}}];
			_veh addEventHandler ["GetIn", {private _veh = _this select 0; if (side (_this select 2) != teamPlayer) then {_veh setVariable ["within",true]}}];
		};

		default {
			// tanks and AA
			_veh addEventHandler ["HandleDamage",{private _veh = _this select 0; if (!canFire _veh) then {_veh removeEventHandler ["HandleDamage",_thisEventHandler]}; _this select 2}];
		};
	};
} else {
	switch (true) do {
		case (unitIsUAV _veh && {_side isEqualTo teamPlayer}): {
			if (crew _veh isNotEqualTo []) then { deleteVehicleCrew _veh };
			[_side, _veh] call A3A_fnc_createVehicleCrew;
		};
		case (_typeX in (FactionGet(all,"vehiclesFixedWing") + FactionGet(all,"vehiclesHelis"))): {
			/*
			_veh addEventHandler ["GetIn", {
				if (_this select 1 != "driver") exitWith {};
				_unit = _this select 2;
				if (!isPlayer _unit and {_unit getVariable ["spawner",false] and {side group _unit == teamPlayer}}) then {
					moveOut _unit;
					[localize "STR_A3A_Create_AIVEHINIT_header", localize "STR_A3A_Create_AIVEHINIT_only_humans"] call A3A_fnc_customHint;
				};
			}];
			*/

			if (_veh isKindOf "Helicopter" && {_typeX in FactionGet(all,"vehiclesTransportAir")}) then {
				_veh setVariable ["within",true];
				_veh addEventHandler ["GetOut", {private _veh = _this select 0; if ((isTouchingGround _veh) and (isEngineOn _veh)) then {if (side (_this select 2) != teamPlayer) then {if (_veh getVariable "within") then {_veh setVariable ["within",false];}}}}];
				_veh addEventHandler ["GetIn", {private _veh = _this select 0; if (side (_this select 2) != teamPlayer) then {_veh setVariable ["within",true]}}];
			};
			_veh addEventHandler ["RopeAttach", {
				params ["_object1", "_rope", "_object2"];
				{
					[_x, false] remoteExec ["setCaptive", _x];
				} forEach crew _object1;
			}]; ///needs testing

			// Friendly aircraft missile defence (IncomingMissile EH) is now attached near the top of this
			// function for all teamPlayer air, so it survives the already-initialised early-exit and does
			// not depend on faction vehicle-list membership. See the A3U_airDefenceInit block above.

			// Friendly aircraft: absorb a fraction of each incoming hit so a single missile/burst
			// doesn't instantly destroy the airframe, letting a tactically-flown aircraft limp home
			// rather than vanish on first contact. Only ever reduces damage (never adds), scoped to
			// player-side air, and the _delta scaling leaves wheel/minor hits essentially untouched.
			// A3U_airDamageAbsorb is the share of incoming damage removed (0 = vanilla, 1 = invulnerable).
			if (_side == teamPlayer) then {
				_veh setVariable ["A3U_airDamageAbsorb", missionNamespace getVariable ["A3U_airDamageAbsorb", 0.4]];
				_veh addEventHandler ["HandleDamage", {
					params ["_veh", "_selection", "_damage", "_source", "_ammo", "_hitIndex"];
					private _absorb = _veh getVariable ["A3U_airDamageAbsorb", 0.4];
					private _old = if (_hitIndex < 0) then { damage _veh } else { _veh getHitIndex _hitIndex };
					private _delta = _damage - _old;
					if (_delta <= 0) exitWith { _damage };
					_old + (_delta * (1 - _absorb))
				}];
			};
		};
	};
};

if ((_veh isKindOf  "LandVehicle") || (_veh isKindOf  "Ship")) then {
	private _staticVehInit = {
		waitUntil { sleep 0.1; !isNil "serverInitDone" };
		params ["_veh", "_flagAction"];
		
		[_veh, _flagAction] remoteExec ["A3A_fnc_flagAction", [teamPlayer, civilian], _veh];
		
		if (locked _veh >= 2) exitWith {};
		private _isUAV = unitIsUAV _veh; // ! HR Garage force-crews all rebel UAVs, so call unlockStatic to update staticsToFlip and available vehicle actions appropriately
		private _saved = _veh in staticsToSave;
		private _flipped = _veh in staticsToFlip;
		_veh call ([A3A_fnc_lockStatic, A3A_fnc_unlockStatic] select (_isUAV || {_saved && {XOR(A3U_enableVehiclesForAI,_flipped)}}));

		// add *all* rebel vehicles to staticsToSave since we don't have an appropriate rebelVehicles var
		// only vehicles in staticsToSave AND near a rebel marker will actually be saved during the save loop
		// this just ensures that the vehicles left near rebel markers are saved regardless of whether they're manned or not
		if (_saved) exitWith {};
		staticsToSave pushBack _veh;
		publicVariable "staticsToSave";
	};

	if ([_veh] call A3A_fnc_isWithinNearestFriendlyMarker) then {
		if (_veh isKindOf "StaticWeapon") then {
			_veh setCenterOfMass [(getCenterOfMass _veh) vectorAdd [0, 0, -1], 0];
			[_veh, "static"] spawn _staticVehInit;
		} else {
			[_veh, "vehiclestatic"] spawn _staticVehInit;
		};
	};
};

if (_side == civilian) then {
	_veh addEventHandler ["HandleDamage",{if (((_this select 1) find "wheel" != -1) and (_this select 4=="") and (!isPlayer driver (_this select 0))) then {0;} else {(_this select 2);};}];
	
	if ((_veh isKindOf "Air")) exitWith {};

	_veh addEventHandler ["HandleDamage", {
		private _veh = _this select 0;
		if (side(_this select 3) == teamPlayer) then {
			_driverX = driver _veh;
			if (side group _driverX == civilian) then {_driverX leaveVehicle _veh};
			_veh removeEventHandler ["HandleDamage", _thisEventHandler];
		};
	}];
};

// Handler for enemy responses to vehicle damage
if (_side == Invaders || _side == Occupants) then {
	_veh addEventHandler ["HandleDamage", {
		params ["_veh", "_part", "_damage", "_source"];
		if (_damage < 0.5) exitWith { nil };			// rough as hell, but whatever
		if (isNil "_source" or {isNull _source or side _source == side _veh}) exitWith { nil };

		_veh removeEventHandler ["HandleDamage", _thisEventHandler];
		if (_veh getVariable "ownerSide" != _veh getVariable "originalSide") exitWith { nil };

		// Add 1/3 cost to recent casualties list on server
		private _vehCost = A3A_vehicleResourceCosts getOrDefault [typeOf _veh, 0];
		[_veh getVariable "ownerSide", getPos _veh, _vehCost/3, _source] remoteExec ["A3A_fnc_addRecentDamage", 2];

		// Attempt to call for support if there's a crew. Assume local, should be true
		if !(isNull group _veh) then { [group _veh, _source] spawn A3A_fnc_callForSupport };
		nil;
	}];

	if (_veh isKindOf "Helicopter") then {
		// Event handler to (usually) get the crew out after crippling damage
		// Doesn't cover dead pilot / live co-pilot case, should eventually be handled by AI routines
		_veh addEventHandler ["Dammaged", {
			params ["_veh"];
			if (canMove _veh) exitWith {};
			Debug("Downed heli handler triggered");
			group _veh leaveVehicle _veh;
			_veh removeEventHandler ["Dammaged", _thisEventHandler];
		}];
	};

	// Crew bail watcher: ground combat vehicles only, enemy-side, feature-gated.
	// Spawns a low-frequency loop that waits until the vehicle is immobilised or
	// badly damaged while live crew remain aboard, then delegates to fn_crewBail.
	// Air vehicles are excluded; the helicopter Dammaged EH above already handles
	// them. Captured/pre-placed/non-faction airframes are unaffected because this
	// block is inside the Invaders/Occupants guard and the isKindOf "Air" check.
	if (!(missionNamespace getVariable ["A3U_tacticalAI_crewBail", true])) then {} else {
	if (!(_veh isKindOf "Air") && {_veh isKindOf "LandVehicle"} && {fullCrew [_veh, "", true] isNotEqualTo []}) then {
		[_veh] spawn {
			params ["_veh"];
			// Wait until the global is available (server init)
			waitUntil { sleep 2; !isNil "serverInitDone" || !alive _veh };
			if (!alive _veh) exitWith {};
			private _threshold = missionNamespace getVariable ["A3U_crewBail_damageThreshold", 0.7];
			while {alive _veh && !(_veh getVariable ["A3A_crewBailed", false])} do {
				sleep 5;
				if (!alive _veh) exitWith {};
				// Trigger when immobilised or damage exceeds threshold AND live crew remain
				private _shouldBail = (!canMove _veh || {damage _veh > _threshold}) && {({alive _x} count crew _veh) > 0};
				if (_shouldBail) then {
					[_veh] spawn A3A_fnc_crewBail;
				};
			};
		};
	};
	};

    _veh addEventHandler ["IncomingMissile", {
		params ["_veh", "_ammo", "_source", "_instigator"];
		private _group = group _veh;
		if (isNull _group or { side _group == teamPlayer }) exitWith { _veh removeEventHandler ["IncomingMissile", _thisEventHandler] };
		private _isRival = (units _group) findIf {_x getVariable ["isRival", false]} != -1;
		if (_isRival) exitWith { _veh removeEventHandler ["IncomingMissile", _thisEventHandler] };

		//it would be really annoying if on each missile launch support will be called
		if (random 10 < tierWar + aggressionOccupants/10) then {
			[_group, _source] spawn A3A_fnc_callForSupport;
		}; 
    }];
};

//check if vehicle is artillery
if(isNumber (configFile >> "CfgVehicles" >> _typeX >> "artilleryScanner") && {(getNumber (configFile >> "CfgVehicles" >> _typeX >> "artilleryScanner") isEqualTo 1)}) then {
	_veh addEventHandler ["Fired", SCRT_fnc_common_triggerArtilleryResponseEH];
	if (!_excludeTrails) then {
		[_veh] call A3A_fnc_addArtilleryTrailEH;
	};
	// Redundant with support system?
	//[_veh] remoteExec ["A3A_fnc_addArtilleryDetectionEH", 2];
};

// EH behaviour:
// GetIn/GetOut/Dammaged: Runs where installed, regardless of locality
// Local: Runs where installed if target was local before or after the transition
// HandleDamage/Killed: Runs where installed, only if target is local
// MPKilled: Runs everywhere, regardless of target locality or install location
// Destruction is handled in an EntityKilled mission event handler, in case of locality changes

if (_side != teamPlayer) then
{
	// Vehicle stealing handler
	// When a rebel first enters a vehicle, fire capture function
	_veh addEventHandler ["GetIn", {

		params ["_veh", "_role", "_unit"];
		if (side group _unit != teamPlayer) exitWith {};		// only rebels can flip vehicles atm
		private _oldside = _veh getVariable ["ownerSide", teamPlayer];
		if (_oldside != teamPlayer) then
		{
			ServerDebug_2("%1 switching side from %2 to rebels",typeOf _veh,_oldside);
			[_veh, teamPlayer, true] call A3A_fnc_vehKilledOrCaptured;
		};
		_veh removeEventHandler ["GetIn", _thisEventHandler];
	}];
};

if(_veh isKindOf "Air") then
{
    //Start airspace control script if rebel player enters
    _veh addEventHandler ["GetIn", {
		params ["_veh", "_role", "_unit"];
		if((side (group _unit) == teamPlayer) && {isPlayer _unit}) then
		{
			// TODO: check this isn't spammed
			[_veh] spawn A3A_fnc_airspaceControl;
		};
    }];
};

if(([_veh] call A3A_Logistics_fnc_getVehCapacity) > 1) then {
	_veh addEventHandler ["Killed", {
		params ["_vehicle", "_killer", "_instigator", "_useEffects"];

		private _cargo = _vehicle call A3A_Logistics_fnc_getCargo;
		if (_cargo isEqualTo []) exitWith {};

		_cargo = _cargo select {typeOf _x isEqualTo FactionGet(reb,"lootCrate")};

		{
			_x setDamage 1; 
			[_x] spawn {
				params["_cargoItem"];
				sleep 4;
				deleteVehicle _cargoItem;
			};
		} forEach _cargo;
	}];
};

// Handler for refunding vehicles after cleanup
if (A3A_vehicleResourceCosts getOrDefault [typeOf _veh, 0] > 0) then {
	_veh addEventHandler ["Deleted", A3A_fnc_vehicleDeletedEH];
};


//add logistics loading to loadable objects
if([typeOf _veh] call A3A_Logistics_fnc_isLoadable) then {[_veh] call A3A_Logistics_fnc_addLoadAction;};

// deletes vehicle if it exploded on spawn...
[_veh] spawn A3A_fnc_cleanserVeh;

//initializes animiation sources and camo variants
if (_side != teamPlayer) then {///might need to change that, tho I'm not sure
	[_veh, _side] call SCRT_fnc_misc_tryInitVehicle;
};

if (!isNull _veh) then {
    [CBA_EVENT_SERVER_INIT_AI_VEHICLE, [_veh, _side]] call FUNCMAIN(triggerServerEvent);
};
