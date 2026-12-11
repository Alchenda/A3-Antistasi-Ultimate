/*
Author: Barbolani, Bob-Murphy, Wurzel0701, Triada

Description:
    Handles the spawned state of locations, scheduling spawning,
    handling simulation state of garrisons, and marking for de-spawning
    (de-spawning handled in the spawning code).

Arguments: <nil>
Return Value: <nil>
Scope: Server
Environment: Scheduled
Public: No
Dependencies:
    Occupants, Invaders, teamPlayer, markersX, forcedSpawn, spawner,
    controlsX, airportsX, milbases, resourcesX, factories, outposts, seports,
    A3A_fnc_createAICities, A3A_fnc_createAIcontrols,
    A3A_fnc_createAIAirplane, A3A_fnc_createAIresources, A3A_fnc_createAIOutposts,
    A3A_fnc_createSDKGarrisons

Example: [] spawn A3A_fnc_distance;
*/

/* -------------------------------------------------------------------------- */
/*                                   defines                                  */
/* -------------------------------------------------------------------------- */

// the spawn units array will update ones at this count cycles
#define COUNT_CYCLES 5
#define ENABLED 0
#define DISABLED 1
#define DESPAWN 2

/* -------------------------------------------------------------------------- */
/*                                 procedures                                 */
/* -------------------------------------------------------------------------- */

// (P8) ENGAGEMENT DORMANCY helper.
// Called from an ENABLED marker that is staying ENABLED this pass. Expects, in the
// caller's scope: _marker, _position, _unitsByMarker, _markerIndexOn, _dormancyOn,
// _dormancyRadius, and the already-computed hostile entity arrays passed via _this.
// _this = [<array of hostile-entity arrays>]
// If the garrison is quiet (no hostile near the marker's footprint and no local unit
// already in COMBAT), foot units are put to sleep with disableAI "PATH" (they stop
// patrolling/pathfinding but still aim+fire). Otherwise dormant units are woken.
// Only "PATH" is touched; TARGET/AUTOTARGET/FSM are left intact so defenders fight.
//
// Wake conditions (any one wakes the whole marker):
//  - a hostile within _dormancyRadius of the marker's EDGE (radius + marker extent), so
//    large airbases/milbases aren't asleep while a fight happens at their perimeter;
//  - any local garrison unit already in COMBAT behaviour, i.e. the garrison has contact
//    (covers long-range engagements from outside the wake radius);
//  - dormancy switched off at runtime (releases everyone we put to sleep).
// A dormant unit that has mounted a vehicle/static is also woken (a driver needs PATH).
//
// Locality: sleeping only applies to units local to this machine (the server). Waking is
// routed with remoteExec to wherever the unit is local NOW, so a unit that changed owner
// after being put to sleep can still be released.
private _applyDormancy = {
    params ["_hostileArrays"];

    // need the index to know the marker's foot units cheaply; bail if it is off
    if (!_markerIndexOn) exitWith {};

    private _units = _unitsByMarker getOrDefault [_marker, []];
    if (_units isEqualTo []) exitWith {};

    private _wake = !_dormancyOn;

    if (!_wake) then {
        // wake radius measured from the marker's edge, not its centre
        private _size = getMarkerSize _marker;
        private _wakeR = _dormancyRadius + ((_size select 0) max (_size select 1));
        {
            if (_x inAreaArray [_position, _wakeR, _wakeR] isNotEqualTo []) exitWith { _wake = true; };
        } forEach _hostileArrays;
    };

    if (!_wake) then {
        // garrison already has contact: the engine flips units to COMBAT on detection
        _wake = (_units findIf { local _x && { behaviour _x == "COMBAT" } }) != -1;
    };

    {
        private _dormant = _x getVariable ["A3A_dormant", false];
        if (_wake || { !isNull objectParent _x }) then {
            if (_dormant) then {
                [_x, "PATH"] remoteExec ["enableAI", _x];
                _x setVariable ["A3A_dormant", false];
            };
        } else {
            // Only sleep units whose PATH is currently on: never adopt a unit that another
            // system deliberately pinned (fn_milBuildings, fn_createAIMilAdmin, ...), or
            // waking it later would set it walking. Skip units mid-maneuver.
            if (!_dormant
                && { local _x }
                && { _x checkAIFeature "PATH" }
                && { !(_x getVariable ["maneuvering", false]) }) then {
                _x disableAI "PATH";
                _x setVariable ["A3A_dormant", true];
            };
        };
    } forEach _units;
};

// SIMULATION RECONCILE helper (HC freeze race).
// Called from an ENABLED marker that is staying ENABLED this pass. Any unit of an ENABLED
// marker should be simulated. A headless client spawning garrison units decides whether to
// freeze them from its own replicated copy of the spawner state (fn_NATOinit,
// fn_FIAinitBASES), and that freeze request can reach the server AFTER the marker's one-shot
// unfreeze pass has run, or before the unit was in this sweep's index. Such units would
// stay frozen (standing still, and dying without a death animation) until the marker
// cycles again. Re-assert simulation every sweep so a stray freeze lasts at most ~1 s.
// Nothing freezes units of an ENABLED marker legitimately, so this is safe.
private _reconcileSimulation = {
    if (!_markerIndexOn) exitWith {};
    {
        if (!simulationEnabled _x) then { _x enableSimulationGlobal true; };
    } forEach (_unitsByMarker getOrDefault [_marker, []]);
};

private _processOccupantMarker = {

    switch (spawner getVariable _marker)
    do
    {
        case ENABLED:
        {
            // if somebody green is inside distanceSPWN
            // or somebody opfor is inside distanceSPWN2
            // PvP disabled: or somebody blufor is Player and is inside distanceSPWN2
            // or this marker is forced spawn than exit (marker still ENABLED)
            if (_teamplayer inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []
                || { _invaders inAreaArray [_position, distanceSPWN2, distanceSPWN2] isNotEqualTo []
                || { _marker in forcedSpawn } }) exitWith {
                    // (P8) marker stays ENABLED: run engagement dormancy. Hostiles to an
                    // Occupant garrison are rebels (teamPlayer) and invaders.
                    call _reconcileSimulation;
                    [[_teamplayer, _invaders]] call _applyDormancy;
                };

            // DISABLE this marker
            spawner setVariable [_marker, DISABLED, true];

            // disable simulation for all marker units
            // (P1) prefer the per-sweep unit index; fall back to the allUnits walk when disabled
            if (_markerIndexOn) then {
                {
                    if (isNull objectParent _x) then { _x enableSimulationGlobal false; };
                } forEach (_unitsByMarker getOrDefault [_marker, []]);
            } else {
                {
                    if (_x getVariable ["markerX", ""] == _marker
                        && { isNull objectParent _x })
                    then { _x enableSimulationGlobal false; };
                } forEach allUnits;
            };
        };

        case DISABLED:
        {
            // if somebody green is inside distanceSPWN
            // or somebody opfor is inside distanceSPWN2
            // or this marker is forced to spawn than ENABLE marker
            if (_teamplayer inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []
                || { _invaders inAreaArray [_position, distanceSPWN2, distanceSPWN2] isNotEqualTo []
                || { _marker in forcedSpawn } })
            then
            {
                // ENABLE this marker
                spawner setVariable [_marker, ENABLED, true];

                // enable simulation for all marker units
                // (P1) prefer the per-sweep unit index; fall back to the allUnits walk when disabled
                if (_markerIndexOn) then {
                    {
                        if (isNull objectParent _x) then { _x enableSimulationGlobal true; };
                    } forEach (_unitsByMarker getOrDefault [_marker, []]);
                } else {
                    {
                        if (_x getVariable ["markerX", ""] == _marker
                            && { isNull objectParent _x })
                        then { _x enableSimulationGlobal true; };
                    } forEach allUnits;
                };
            }
            else
            {
                // if somebody green is inside distanceSPWN1
                // or somebody opfor is inside distanceSPWN than exit (marker still DISABLED)
                if (_teamplayer inAreaArray [_position, distanceSPWN1, distanceSPWN1] isNotEqualTo []
                    || { _invaders inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo [] })
                exitWith {};

                // DESPAWN this marker
                spawner setVariable [_marker, DESPAWN, true];
            };
        };

        case DESPAWN:
        {
            // if nobody green is inside distanceSPWN
            // and nobody opfor is inside distanceSPWN2
            // and marker is not forced to spawn than exit (marker still DESPAWN)
            if (_teamplayer inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo []
                && { _invaders inAreaArray [_position, distanceSPWN2, distanceSPWN2] isEqualTo []
                && { !(_marker in forcedSpawn) } }) exitWith {};

            // (P7) SOFT AGGREGATE CAP: when over the active-AI budget, defer brand-new
            // garrison re-spawns. Only skip markers with NO hostile within distanceSPWN
            // (the tight radius) and not forced; a hostile actually at the gate still
            // spawns. This keeps count down without starving active fights.
            if (_softCapOver
                && { !(_marker in forcedSpawn) }
                && { _teamplayer inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo [] }
                && { _invaders inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo [] }) exitWith {};

            // ENABLE this marker
            spawner setVariable [_marker, ENABLED, true];

            switch (true)
            do
            {
                case (_marker in citiesX):
                {
                    [[_marker], "A3A_fnc_createAICities"] call A3A_fnc_scheduler;
                };

                case (_marker in controlsX):
                {
                    [[_marker], "A3A_fnc_createAIcontrols"] call A3A_fnc_scheduler;
                };

                // Prevent other routines taking spawn places
                [_marker, 1] call A3A_fnc_addTimeForIdle;

                case (_marker in airportsX):
                {
                    [[_marker], "A3A_fnc_createAIAirplane"] call A3A_fnc_scheduler;
                };

                case (_marker in resourcesX);
                case (_marker in factories):
                {
                    [[_marker], "A3A_fnc_createAIresources"] call A3A_fnc_scheduler;
                };

                case (_marker in outposts);
                case (_marker in seaports):
                {
                    [[_marker], "A3A_fnc_createAIOutposts"] call A3A_fnc_scheduler;
                };

                case(_marker in milbases):
                {
                    [[_marker],"A3A_fnc_createAIMilbase"] call A3A_fnc_scheduler;
                };

                case (_marker in milAdministrationsX):
                {
                    [[_marker], "A3A_fnc_createAIMilAdmin"] call A3A_fnc_scheduler;
                };
            };
        };
    };
};

private _processFIAMarker = {

    switch (spawner getVariable _marker)
    do
    {
        case ENABLED:
        {
            // if somebody blufor is inside distanceSPWN
            // or somebody opfor is inside distanceSPWN
            // or somebody green is control unit and is inside distanceSPWN2
            // or marker is forced to spawn than exit (marker still ENABLED)
            if (_occupants inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []
                || { _invaders inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []
                || { _players inAreaArray [_position, distanceSPWN2, distanceSPWN2] isNotEqualTo []
                || { _marker in forcedSpawn } }}) exitWith {
                    // (P8) marker stays ENABLED: run engagement dormancy. Hostiles to an
                    // FIA (rebel) garrison are occupants, invaders and enemy players.
                    call _reconcileSimulation;
                    [[_occupants, _invaders, _players]] call _applyDormancy;
                };

            // DISABLE marker
            spawner setVariable [_marker, DISABLED, true];

            // disable simulation for all marker units
            // (P1) prefer the per-sweep unit index; fall back to the allUnits walk when disabled
            if (_markerIndexOn) then {
                {
                    if (isNull objectParent _x) then { _x enableSimulationGlobal false; };
                } forEach (_unitsByMarker getOrDefault [_marker, []]);
            } else {
                {
                    if (_x getVariable ["markerX", ""] == _marker
                        && { isNull objectParent _x }) then { _x enableSimulationGlobal false; };
                } forEach allUnits;
            };
        };

        case DISABLED:
        {
            // if somebody blufor is inside distanceSPWN
            // or sombody opfor is inside distanceSPWN
            // or somebody green is player and is inside distanceSPWN2
            // or marker is forced spawn than ENABLE marker
            if (_occupants inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []
                || { _invaders inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []
                || { _players inAreaArray [_position, distanceSPWN2, distanceSPWN2] isNotEqualTo []
                || { _marker in forcedSpawn } }})
            then
            {
                // ENABLE this marker
                spawner setVariable [_marker, ENABLED, true];

                // enable simulation for all marker units
                // (P1) prefer the per-sweep unit index; fall back to the allUnits walk when disabled
                if (_markerIndexOn) then {
                    {
                        if (isNull objectParent _x) then { _x enableSimulationGlobal true; };
                    } forEach (_unitsByMarker getOrDefault [_marker, []]);
                } else {
                    {
                        if (_x getVariable ["markerX", ""] == _marker && {
                            isNull objectParent _x }) then { _x enableSimulationGlobal true; };
                    } forEach allUnits;
                };
            }
            else
            {
                // if sombody blufor is inside distanceSPWN1
                // or somebody opfor is inside distanceSPWN1
                // or somebody green is player and is inside distanceSPWN
                // then exit (marker still DISABLED)
                if (_occupants inAreaArray [_position, distanceSPWN1, distanceSPWN1] isNotEqualTo []
                    || { _invaders inAreaArray [_position, distanceSPWN1, distanceSPWN1] isNotEqualTo []
                    || { _players inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo [] }})
                exitWith {};

                // DESPAWN this marker
                spawner setVariable [_marker, DESPAWN, true];
            };
        };

        case DESPAWN:
        {
            // if nobody blufor is inside distanceSPWN
            // and nobody opfor is inside distanceSPWN
            // and nobody green player is inside distanceSPWN2
            // and marker is not forced spawn then exit (marker still DESPAWN)
            if (_occupants inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo []
                && { _invaders inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo []
                && { _players inAreaArray [_position, distanceSPWN2, distanceSPWN2] isEqualTo []
                && { !(_marker in forcedSpawn) } }}) exitWith {};

            // (P7) SOFT AGGREGATE CAP: when over the active-AI budget, defer brand-new
            // garrison re-spawns. Only skip markers with NO hostile within distanceSPWN
            // (the tight radius) and not forced; a hostile actually at the gate still spawns.
            if (_softCapOver
                && { !(_marker in forcedSpawn) }
                && { _occupants inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo [] }
                && { _invaders inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo [] }
                && { _players inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo [] }) exitWith {};

            // ENABLED this marker
            spawner setVariable [_marker, ENABLED, true];

            // run spawn procedures
            switch (true) do {
                case (_marker in watchpostsFIA): {
                    [[_marker],"SCRT_fnc_outpost_createWatchpostDistance"] call A3A_fnc_scheduler;
                };
                case (_marker in roadblocksFIA): {
                    [[_marker],"SCRT_fnc_outpost_createRoadblockDistance"] call A3A_fnc_scheduler;
                };
                case (_marker in aapostsFIA): {
                    [[_marker],"SCRT_fnc_outpost_createAaDistance"] call A3A_fnc_scheduler;
                };
                case (_marker in atpostsFIA): {
                    [[_marker],"SCRT_fnc_outpost_createAtDistance"] call A3A_fnc_scheduler;
                };
                case (_marker in hmgpostsFIA): {
                    [[_marker],"SCRT_fnc_outpost_createHmgDistance"] call A3A_fnc_scheduler;
                };

                case !(_marker in controlsX): {
                    [[_marker], "A3A_fnc_createSDKGarrisons"] call A3A_fnc_scheduler;
                };
            };
        };
    };
};

private _processInvaderMarker = {

    switch (spawner getVariable _marker)
    do
    {
        case ENABLED:
        {
            // if somebody green is inside distanceSPWN
            // or somebody blufor is inside distanceSPWN2
            // or marker is forced spawn then exit (marker still ENABLED)
            if (_teamplayer inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []
                || { _occupants inAreaArray [_position, distanceSPWN2, distanceSPWN2] isNotEqualTo []
                || { _marker in forcedSpawn } }) exitWith {
                    // (P8) marker stays ENABLED: run engagement dormancy. Hostiles to an
                    // Invader garrison are rebels (teamPlayer) and occupants.
                    call _reconcileSimulation;
                    [[_teamplayer, _occupants]] call _applyDormancy;
                };

            // DISABLE this marker
            spawner setVariable [_marker, DISABLED, true];

            // disable simulation for all marker units
            // (P1) prefer the per-sweep unit index; fall back to the allUnits walk when disabled
            if (_markerIndexOn) then {
                {
                    if (isNull objectParent _x) then { _x enableSimulationGlobal false; };
                } forEach (_unitsByMarker getOrDefault [_marker, []]);
            } else {
                {
                    if (_x getVariable ["markerX", ""] == _marker
                        && { isNull objectParent _x }) then { _x enableSimulationGlobal false; };
                } forEach allUnits;
            };
        };

        case DISABLED:
        {
            // if somebody green is inside distanceSPWN
            // or somebody bluefor is inside distanceSPWN2
            // or marker is forced spawn then ENABLED this marker
            if (_teamplayer inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []
                || { _occupants inAreaArray [_position, distanceSPWN2, distanceSPWN2] isNotEqualTo []
                || { _marker in forcedSpawn } })
            then
            {
                // ENABLE this marker
                spawner setVariable [_marker, ENABLED, true];

                // enable simulation for all marker units
                // (P1) prefer the per-sweep unit index; fall back to the allUnits walk when disabled
                if (_markerIndexOn) then {
                    {
                        if (isNull objectParent _x) then { _x enableSimulationGlobal true; };
                    } forEach (_unitsByMarker getOrDefault [_marker, []]);
                } else {
                    {
                        if (_x getVariable ["markerX", ""] == _marker
                            && { isNull objectParent _x }) then { _x enableSimulationGlobal true; };
                    } forEach allUnits;
                };
            }
            else
            {
                // if somebody green is inside distanceSPWN1
                // or somebody bluefor is inside distanceSPWN then exit (marker still DISABLED)
                if (_teamplayer inAreaArray [_position, distanceSPWN1, distanceSPWN1] isNotEqualTo []
                    || { _occupants inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo [] })
                exitWith {};

                // DESPAWN this marker
                spawner setVariable [_marker, DESPAWN, true];
            };
        };

        case DESPAWN:
        {
            // if nobody is inside distanceSPWN
            // and nobody is inside distanceSPWN2
            // and marker is not forced to spawn then exit (marker still DESPAWN)
            if (_teamplayer inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo []
                && { _occupants inAreaArray [_position, distanceSPWN2, distanceSPWN2] isEqualTo []
                && { !(_marker in forcedSpawn) } }) exitWith {};

            // (P7) SOFT AGGREGATE CAP: when over the active-AI budget, defer brand-new
            // garrison re-spawns. Only skip markers with NO hostile within distanceSPWN
            // (the tight radius) and not forced; a hostile actually at the gate still spawns.
            if (_softCapOver
                && { !(_marker in forcedSpawn) }
                && { _teamplayer inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo [] }
                && { _occupants inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo [] }) exitWith {};

            // ENABLE this marker
            spawner setVariable [_marker, ENABLED, true];

            switch (true)
            do
            {
                case (_marker in citiesX):
                {
                    [[_marker], "A3A_fnc_createAICities"] call A3A_fnc_scheduler;
                };

                case (_marker in controlsX):
                {
                    [[_marker], "A3A_fnc_createAIcontrols"] call A3A_fnc_scheduler;
                };

                // Prevent other routines taking spawn places
                [_marker, 1] call A3A_fnc_addTimeForIdle;

                case (_marker in airportsX):
                {
                    [[_marker], "A3A_fnc_createAIAirplane"] call A3A_fnc_scheduler;
                };

                case (_marker in resourcesX);
                case (_marker in factories):
                {
                    [[_marker], "A3A_fnc_createAIresources"] call A3A_fnc_scheduler;
                };

                case (_marker in outposts);
                case (_marker in seaports):
                {
                    [[_marker], "A3A_fnc_createAIOutposts"] call A3A_fnc_scheduler;
                };

                case(_marker in milbases):
                {
                    [[_marker],"A3A_fnc_createAIMilbase"] call A3A_fnc_scheduler;
                };
            };
        };
    };
};

private _processCityCivMarker = {

    // No garrison to disable, so use a despawn time threshold instead of inner/outer radii
    private _spawnKey = _marker + "_civ";
    private _timeKey = _spawnKey + "_time";

    switch (spawner getVariable _spawnKey)
    do
    {
        case ENABLED:
        {
            // if player is inside distanceSPWN, reset the timer
            if (_players inAreaArray [_position, distanceSPWN, distanceSPWN] isNotEqualTo []) exitWith 
            {
                spawner setVariable [_timeKey, time + 30, false];
            };
            if (spawner getVariable _timeKey > time) exitWith {};

            // DESPAWN marker
            spawner setVariable [_spawnKey, DESPAWN, true];
        };

        case DESPAWN:
        {
            // if no player is inside distanceSPWN, leave despawned
            if (_players inAreaArray [_position, distanceSPWN, distanceSPWN] isEqualTo []) exitWith {};

            // ENABLED this marker
            spawner setVariable [_spawnKey, ENABLED, true];
            spawner setVariable [_timeKey, time + 30, false];

            if !(_marker in destroyedSites) then
            {
                [[_marker], "A3A_fnc_createAmbientCiv"] call A3A_fnc_scheduler;
                [[_marker], "A3A_fnc_createAmbientCivTraffic"] call A3A_fnc_scheduler;
                [[_marker], "SCRT_fnc_rivals_trySpawnWanderingGroup"] call A3A_fnc_scheduler;
            };
        };
    };
};


/* -------------------------------------------------------------------------- */
/*                                    start                                   */
/* -------------------------------------------------------------------------- */

if !(isServer) exitWith {};

waitUntil { sleep 0.1; if !(isNil "theBoss") exitWith { true }; false };

// Prepare spawner values for civ part of city spawning
{ spawner setVariable [_x + "_civ", 2] } forEach citiesX;

/* ------------------------------ endless cycle ----------------------------- */

private _time = 1 / count ((markersX + milAdministrationsX));
private _counter = 0;
private _teamplayer = [];
private _occupants = [];
private _invaders = [];
private _players = [];
private _playerVehicles = [];

// Perf/behaviour toggles and shared per-sweep state (read fresh each sweep below so
// live tunable changes take effect). Declared here so the processor closures, which
// run in this same scope, can read them.
private _markerIndexOn = true;
private _unitsByMarker = createHashMap;
private _dormancyOn = false;
private _dormancyRadius = 300;
private _softCapOver = false;

private ["_markers", "_marker", "_position"];

while { true }
do
{
    _counter = _counter + 1;

    // (P1) MARKER UNIT INDEX: build ONE unit-by-marker index per full sweep instead of
    // walking allUnits inside every marker's sim-toggle block. When the toggle is off we
    // leave the index empty and the processors fall back to the original forEach allUnits.
    _markerIndexOn = missionNamespace getVariable ["A3U_perf_markerIndex", true];
    _unitsByMarker = createHashMap;
    if (_markerIndexOn) then {
        {
            private _mk = _x getVariable ["markerX", ""];
            if (_mk != "") then { (_unitsByMarker getOrDefault [_mk, [], true]) pushBack _x };
        } forEach allUnits;
    };

    // (P8) ENGAGEMENT DORMANCY toggle + radius, read once per sweep.
    _dormancyOn = missionNamespace getVariable ["A3U_dormancy_enabled", true];
    _dormancyRadius = missionNamespace getVariable ["A3U_dormancy_wakeRadius", 300];

    // (P7) SOFT AGGREGATE CAP: compute the local AI headcount once per sweep and flag
    // whether we are over budget. 0 = disabled. Conservative: only defers brand-new
    // re-spawns for markers with no hostile at the gate (see DESPAWN cases).
    private _softCap = missionNamespace getVariable ["A3U_maxActiveAISoft", 0];
    _softCapOver = false;
    if (_softCap > 0) then {
        private _activeAI = { local _x && { _x isKindOf "Man" } } count allUnits;
        _softCapOver = _activeAI > _softCap;
    };

    if (_counter > COUNT_CYCLES)
    then
    {
        _counter = 0;

        // STANDING-CORPSE FIX: a unit killed while its simulation was disabled (garrison of a
        // DISABLED marker shot from beyond spawn range, or a stray HC freeze) never plays its
        // death animation and stays upright. Dead units drop out of allUnits, so the marker
        // unfreeze passes never see them again. Re-enable simulation on any frozen corpse so it
        // falls. Nothing freezes dead bodies deliberately.
        {
            if (!simulationEnabled _x) then { _x enableSimulationGlobal true; };
        } forEach allDeadMen;

        // only count one spawner per vehicle
        _occupants = units Occupants select { _x getVariable ["spawner", false] and _x == effectiveCommander vehicle _x };
        _invaders = units Invaders select { _x getVariable ["spawner", false] and _x == effectiveCommander vehicle _x };

        // Exclude players in fast-moving fixed-wing aircraft
        _teamplayer = units teamPlayer select {
            private _veh = vehicle _x;
            _x getVariable ["spawner", false] and _x == effectiveCommander _veh
            and (_veh == _x or {!(_veh isKindOf "Plane" and (!isTouchingGround _veh or speed _veh > 80))})
        };
        // Add in rebel-controlled UAVs
        _teamplayer append (allUnitsUAV select { side group _x == teamPlayer });

        // Players array is used to spawn civilians in cities and rebel garrisons, so ignore remote controlled and airborne units
        // Players array is used to spawn civilians in cities and rebel garrisons, so ignore airborne units and translate remote-control
        _players = [];
        _playerVehicles = [];
        {
            private _rp = _x getVariable ["owner", _x];         // real player unit in remote-control case
            private _veh = vehicle _rp;
            if (_veh in _playerVehicles) then { continue };
            if (_veh isNotEqualTo _rp) then { _playerVehicles pushBackUnique _veh};
            if (_veh == _rp or {!(_veh isKindOf "Air" and speed _veh > 50)}) then { _players pushBack _rp };
        } forEach (allPlayers - entities "HeadlessClient_F");
    };

    {
        sleep _time;

        _marker = _x;
        _position = getMarkerPos (_marker);

        switch (sidesX getVariable [_marker, sideUnknown])
        do
        {
            case Occupants: _processOccupantMarker;
            case Invaders: _processInvaderMarker;
            case teamPlayer: _processFIAMarker;
        };

        if (_marker in citiesX) then { call _processCityCivMarker };

    } forEach (markersX + milAdministrationsX);
};
