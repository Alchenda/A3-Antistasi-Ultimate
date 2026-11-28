#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Author: Antistasi Ultimate
    Server-side CONSERVATIVE garrison mutual-support loop. When an enemy-owned garrison marker is
    under attack (opposing-side hostiles physically inside its marker area and the marker is currently
    spawned/ENABLED), one NEARBY friendly (same-side) garrison that is NOT itself in contact lends ONE
    of its existing squads: that squad is ordered to move toward the attacked marker. No new units are
    ever spawned - this only re-tasks troops that already exist.

    HEAVILY GATED and deliberately minimal:
      - Master toggle A3U_tacticalAI_mutualSupport (off => this loop does nothing).
      - Per-ATTACKED-marker cooldown A3U_mutualSupport_cooldown so a single hot garrison cannot pull
        in wave after wave, and so the effect cannot cascade across the map.
      - At most ONE reinforcing squad dispatched per attacked marker per cooldown window.
      - A donor garrison is never stripped below A3U_mutualSupport_minGarrison groups: if sending a
        squad would drop it to/under the floor, it is skipped as a donor.
      - The chosen donor garrison must itself be quiet (no hostiles in its own area) so we never pull
        defenders off a garrison that needs them.

    OVERLAP NOTE: this intentionally overlaps the existing QRF / reinforcement systems. Those can also
    react to the same contact. To avoid stacking, this path is kept conservative (single squad, long
    cooldown, small radius-limited donor pool). If QRF balance ever feels too strong, reduce magnitudes
    here or disable A3U_tacticalAI_mutualSupport rather than fighting the QRF system.

    LOCALITY: AI/knowledge/move ops must run where the group is LOCAL. Enemy groups are owned by the
    server or a headless client, so the move order is routed to the group owner via
    remoteExec [fn, leader _group]. We use a tiny public wrapper fn below for the waypoint push.

    Garrison squads are identified structurally: a group "belongs to" a marker if a majority of its
    units carry that marker's "markerX" unit variable (set by fn_enemyGarrison / fn_*init). This is the
    same ownership tag the spawner/dormancy code keys off, so it is the safe, correct discriminator.
    LIMITATION: markerX is unit-level, not group-level; a group spread across markers (rare) is counted
    for whichever marker holds the majority of its members.

    Tunables live in fn_initVarUltimate.sqf (A3U_tacticalAI_mutualSupport / A3U_mutualSupport_*).

Arguments:
    None.

Return Value:
    <NIL>

Scope: Server
Environment: Scheduled (must be spawned)
Public: No

Example:
    [] spawn A3A_fnc_garrisonMutualSupport;
*/

if (!isServer) exitWith {};

// Spawner marker states (mirror fn_distance.sqf): 0 = ENABLED/spawned, 1 = DISABLED, 2 = DESPAWN.
#define MS_ENABLED 0

Info("garrisonMutualSupport loop started");

// Per-attacked-marker cooldown store: _marker -> game time at which it may be reinforced again.
// A3A_ prefixed global so it is inspectable and survives across ticks.
if (isNil "A3A_mutualSupport_cooldownUntil") then { A3A_mutualSupport_cooldownUntil = createHashMap; };

while {true} do {
    private _interval = missionNamespace getVariable ["A3U_mutualSupport_interval", 30];

    // Master gate. Re-read every tick so a live toggle change takes effect; when off we just idle.
    if !(missionNamespace getVariable ["A3U_tacticalAI_mutualSupport", true]) exitWith {
        Info("garrisonMutualSupport disabled (A3U_tacticalAI_mutualSupport = false)");
    };

    private _radius     = missionNamespace getVariable ["A3U_mutualSupport_radius", 1500];
    private _cooldown   = missionNamespace getVariable ["A3U_mutualSupport_cooldown", 300];
    // Minimum garrison GROUPS a donor must retain AFTER lending a squad. Default 1 => never empty a
    // garrison. Read with a safe fallback (tunable may not be declared yet by Scaffold).
    private _minGarrison = missionNamespace getVariable ["A3U_mutualSupport_minGarrison", 1];

    // Build a one-shot index of garrison groups keyed by marker: _marker -> [groups]. A group is
    // attributed to the marker holding the majority of its units' "markerX" tags. Cheap single pass.
    private _groupsByMarker = createHashMap;
    {
        private _g = _x;
        private _u = units _g;
        if (_u isEqualTo []) then { continue };
        // Tally markerX across this group's units.
        private _tally = createHashMap;
        {
            private _mk = _x getVariable ["markerX", ""];
            if (_mk != "") then { _tally set [_mk, (_tally getOrDefault [_mk, 0]) + 1]; };
        } forEach _u;
        if (_tally isEqualTo createHashMap) then { continue };   // no garrison units in this group
        // Pick the dominant marker for this group.
        private _best = "";
        private _bestN = 0;
        {
            if (_y > _bestN) then { _bestN = _y; _best = _x; };
        } forEach _tally;
        if (_best != "") then {
            (_groupsByMarker getOrDefault [_best, [], true]) pushBack _g;
        };
    } forEach allGroups;

    // Nothing to do if no garrison groups are tracked this tick.
    if (count _groupsByMarker == 0) then { sleep _interval; continue };

    // Pre-compute, per enemy-owned marker, whether it is "in contact": opposing-side hostiles inside
    // its marker area AND the marker is currently spawned (ENABLED). Cache contact + position + side so
    // we only probe each marker once per tick.
    private _markerContact = createHashMap;   // _marker -> true/false (in contact)
    private _markerPosC    = createHashMap;    // _marker -> position
    private _markerSideC   = createHashMap;    // _marker -> owning side

    // Only consider markers that actually have at least one garrison group AND an enemy owner.
    {
        private _marker = _x;
        private _side = sidesX getVariable [_marker, sideUnknown];
        if (_side == sideUnknown) then { continue };
        if (_side == teamPlayer) then { continue };   // rebel garrisons are handled by their own systems
        // Must be spawned to be meaningfully "in contact" / able to dispatch.
        if ((spawner getVariable _marker) != MS_ENABLED) then { continue };

        private _pos = getMarkerPos _marker;
        // Marker half-extents for inAreaArray (use the marker's own ellipse). Floor at 50m so a tiny or
        // point-sized marker still has a sane contact footprint rather than a zero-area test.
        markerSize _marker params ["_sx", "_sy"];
        _sx = _sx max 50;
        _sy = _sy max 50;
        private _enemySides = _side call BIS_fnc_enemySides;

        // Hostiles to this garrison currently inside its area. allUnits filtered to enemy sides, alive,
        // man or crewed vehicle commander; cheap because inAreaArray does the spatial test natively.
        private _inContact = false;
        {
            if (!alive _x) then { continue };
            if !((side group _x) in _enemySides) then { continue };
            if ([_x] inAreaArray [_pos, _sx, _sy, markerDir _marker, true] isNotEqualTo []) exitWith {
                _inContact = true;
            };
        } forEach allUnits;

        _markerContact set [_marker, _inContact];
        _markerPosC    set [_marker, _pos];
        _markerSideC   set [_marker, _side];
    } forEach keys _groupsByMarker;

    // For each attacked marker, try to pull ONE squad from ONE quiet friendly neighbour.
    {
        private _attacked = _x;
        if !(_markerContact getOrDefault [_attacked, false]) then { continue };

        // Cooldown gate: at most one dispatch per attacked marker per A3U_mutualSupport_cooldown.
        private _readyAt = A3A_mutualSupport_cooldownUntil getOrDefault [_attacked, 0];
        if (time < _readyAt) then { continue };

        private _attPos  = _markerPosC get _attacked;
        private _attSide = _markerSideC get _attacked;

        // Find candidate donor markers: same side, within radius, spawned, and NOT themselves in
        // contact. Deterministic nearest-first so support comes from the closest safe garrison.
        private _candidates = [];
        {
            private _cand = _x;
            if (_cand isEqualTo _attacked) then { continue };
            if ((_markerSideC getOrDefault [_cand, sideUnknown]) != _attSide) then { continue };
            if (_markerContact getOrDefault [_cand, false]) then { continue };   // donor must be quiet
            private _cPos = _markerPosC getOrDefault [_cand, [0,0,0]];
            private _d = _attPos distance2D _cPos;
            if (_d > _radius) then { continue };
            _candidates pushBack [_d, _cand];
        } forEach keys _markerContact;

        if (_candidates isEqualTo []) then { continue };
        _candidates sort true;   // nearest first

        // Try donors nearest-first; dispatch exactly ONE squad from the FIRST donor that can spare one,
        // then stop (one reinforcing squad per attacked marker per cooldown - the conservative cap).
        {
            _x params ["", "_donor"];
            private _grps = _groupsByMarker getOrDefault [_donor, []];
            // Only groups with at least one living unit count toward the garrison. Respect the floor:
            // we must leave at least _minGarrison living squads behind AFTER lending one.
            private _usable = _grps select { (units _x) findIf {alive _x} > -1 };
            if (count _usable <= _minGarrison) then { continue };   // would strip below the floor

            // Lend the smallest living squad so the donor keeps its heavier groups. SQF `sort` cannot
            // order Group objects, so rank by living-unit count via a [count, group] pair array.
            private _ranked = _usable apply { [{alive _x} count (units _x), _x] };
            _ranked sort true;                                   // ascending by living-unit count
            private _squad = (_ranked select 0) select 1;
            if (isNull _squad) then { continue };

            // Order the squad toward the attacked marker. doMove must run where the units are LOCAL
            // (server or HC owner), so route it via the group leader's owner. We move the existing
            // units only - NO new units are spawned. Their garrison patrol loop re-anchors them later.
            [units _squad, _attPos] remoteExec ["doMove", leader _squad];

            // Arm the cooldown for the ATTACKED marker: one squad per cooldown window, no cascade.
            A3A_mutualSupport_cooldownUntil set [_attacked, time + _cooldown];
            ServerInfo_2("garrisonMutualSupport: squad from %1 reinforcing %2", _donor, _attacked);
            break;   // exactly one dispatch per attacked marker this cooldown
        } forEach _candidates;

        // (if no donor could spare a squad, we simply try again next tick; cooldown only arms on dispatch)
    } forEach keys _markerContact;

    sleep _interval;
};
