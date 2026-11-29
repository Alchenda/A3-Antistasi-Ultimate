#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Author: Antistasi Ultimate
    Server-side loop that spreads morale between nearby FRIENDLY enemy ground groups (Occupants/Invaders).
    Morale is contagious: a routed neighbour drags a steady group down a little, a confident neighbour
    steadies a shaky one. Each tick every in/near-combat group is nudged TOWARD the AVERAGE confidence of
    its same-side neighbours within A3U_contagion_radius, by a small fraction A3U_contagion_rate.

    This is the group analogue of fn_groundDetection: same server guard, same allGroups scan with the
    Occupants/Invaders filter, same locality-safe write routing. Confidence state lives in the group-local
    vars A3A_groupConfidence / A3A_confStamp, read via the A3A_fnc_groupConfidence getter (which also lazily
    recovers), and written where the group is LOCAL - if a group is owned by a headless client we route the
    write there via remoteExec of A3A_fnc_setGroupConfidence.

    FEEDBACK SAFETY (critical): this is a diffusion step, not a gain stage. We (a) move each group only ONE
    small step per tick (A3U_contagion_rate, kept well below 1), (b) pull toward the AVERAGE of neighbours
    (never a sum), (c) compute every target from a SNAPSHOT of confidences read at the start of the tick so
    writes within a tick cannot cascade, and (d) clamp to 0..1. Every write goes through
    A3A_fnc_setGroupConfidence where the group is LOCAL (routed to the owner for HC-owned groups); that
    setter also mirrors the value back to the server so this loop's server-side snapshot reflects HC-owned
    groups' true confidence (decayed by reactSuppression/AIreactOnKill on the HC). Averaging is strictly contractive: the
    spread of the field can only shrink, so it cannot oscillate or blow up. Only groups actually in/near
    combat are affected, so quiet rear groups neither emit nor absorb morale swings.

    Tunables live in fn_initVarUltimate.sqf (A3U_contagion_* / toggle A3U_tacticalAI_moraleContagion).

Arguments:
    None.

Return Value:
    <NIL>

Scope: Server
Environment: Scheduled (must be spawned)
Public: No

Example:
    [] spawn A3A_fnc_moraleContagion;
*/
if (!isServer) exitWith {};
if !(missionNamespace getVariable ["A3U_tacticalAI_moraleContagion", true]) exitWith {
    Info("moraleContagion disabled (A3U_tacticalAI_moraleContagion = false)");
};

Info("moraleContagion loop started");

while {true} do {
    private _interval = missionNamespace getVariable ["A3U_contagion_interval", 10];
    private _radius = missionNamespace getVariable ["A3U_contagion_radius", 150];
    private _rate = (missionNamespace getVariable ["A3U_contagion_rate", 0.1]) max 0 min 1;

    // Enemy ground groups that exist and are in or near combat. "In/near combat" = engine combat/aware
    // behaviour or a shaken confidence, so quiet rear groups neither emit nor absorb swings. Cheap filter.
    private _grps = allGroups select {
        side _x in [Occupants, Invaders]
        && {units _x isNotEqualTo []}
        && {
            private _bm = behaviour (leader _x);
            _bm in ["COMBAT", "AWARE"] || {([_x] call A3A_fnc_groupConfidence) < 0.9}
        }
    };

    if (count _grps < 2) then { sleep _interval; continue };

    // SNAPSHOT: read every candidate group's confidence + leader position ONCE up front. All targets below
    // are computed from this frozen snapshot so writes during this tick cannot cascade into each other.
    private _snap = _grps apply {
        private _g = _x;
        private _ldr = leader _g;
        [_g, ([_g] call A3A_fnc_groupConfidence), (getPosATL _ldr), _ldr]
    };

    {
        _x params ["_g", "_conf", "_pos", "_ldr"];
        private _mySide = side _g;

        // Average confidence of same-side neighbours within radius (from the snapshot, self excluded).
        private _sum = 0;
        private _n = 0;
        {
            _x params ["_og", "_oconf", "_opos"];
            if (_og isNotEqualTo _g && {side _og == _mySide} && {_opos distance _pos <= _radius}) then {
                _sum = _sum + _oconf;
                _n = _n + 1;
            };
        } forEach _snap;

        if (_n > 0) then {
            private _avg = _sum / _n;
            // One small step toward the neighbour average (diffusion, contractive, clamped 0..1).
            private _new = ((_conf + (_avg - _conf) * _rate) max 0) min 1;
            // Only bother writing on a meaningful change to avoid needless remoteExec traffic.
            if (abs (_new - _conf) > 0.001) then {
                // Write via the central setter where the group is LOCAL. For a server-local group that is
                // a direct local call; for an HC-owned group we route the setter to its owner, and the
                // setter mirrors the value back to the server so our next-tick snapshot stays correct.
                if (local _g) then {
                    [_g, _new, time] call A3A_fnc_setGroupConfidence;
                } else {
                    [_g, _new, time] remoteExec ["A3A_fnc_setGroupConfidence", groupOwner _g];
                };
            };
        };
    } forEach _snap;

    sleep _interval;
};
