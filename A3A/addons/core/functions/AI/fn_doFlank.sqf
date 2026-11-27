params ["_unitsX", "_nearX", ["_baseOfFire", []]];

private _LeaderX = leader (_unitsX select 0);

private _ang = _LeaderX getDir _nearX;
private _dist = (_LeaderX distance _nearX) * 1.3;
private _flankAng = 45;
if ((missionNamespace getVariable ["A3U_tacticalAI_sfTactics", true]) and {(_LeaderX getVariable ["unitPrefix", ""]) in ["SF", "elite"]}) then {_flankAng = missionNamespace getVariable ["A3U_sf_flankAngle", 60]};
private _pos1 = _LeaderX getPos [_dist,_ang + _flankAng];
private _pos2 = _LeaderX getPos [_dist,_ang - _flankAng];

{
	_x setVariable ["maneuvering",true];
	private _pos = [_pos2, _pos1] select (floor (_forEachIndex/2) == (_forEachIndex / 2));
	_x doMove _pos;
	[_x,_nearX,_pos] spawn {
		params ["_unit", "_nearX", "_pos"];
		private _timeOut = time + 60;
		while {(_unit getVariable ["maneuvering",true]) and (time < _timeOut)} do {
			if (_unit distance _pos < 3) then {_unit doMove (position _nearX)};
			if (!([_nearX] call A3A_fnc_canFight) or !([_unit] call A3A_fnc_canFight)) exitWith {};
			sleep 3;
		};
	};
} forEach _unitsX;
_timeOut = time + 60;

// T1: base-of-fire lays suppressing fire on the enemy while the maneuver element moves.
if ((missionNamespace getVariable ["A3U_tacticalAI_boundingOverwatch", true]) and {_baseOfFire isNotEqualTo []}) then {
	[_unitsX, _nearX, _baseOfFire] spawn {
		params ["_unitsX", "_nearX", "_baseOfFire"];
		private _refresh = missionNamespace getVariable ["A3U_bound_suppressRefresh", 10];
		private _dur = missionNamespace getVariable ["A3U_bound_suppressDuration", 12];
		private _end = time + 60;
		while {time < _end and {!isNull _nearX} and {[_nearX] call A3A_fnc_canFight} and {(_unitsX findIf {alive _x and {_x getVariable ["maneuvering", false]}}) != -1}} do {
			{
				if (([_x] call A3A_fnc_canFight) and {isNull objectParent _x} and {([objNull, "VIEW"] checkVisibility [eyePos _nearX, eyePos _x]) > 0}) then {
					_x commandSuppressiveFire _nearX;
					_x suppressFor _dur;
				};
			} forEach _baseOfFire;
			sleep _refresh;
		};
	};
};

waitUntil {sleep 5; !([_nearX] call A3A_fnc_canFight) or (time > _timeOut)};

{_x call A3A_fnc_recallGroup} forEach _unitsX;
