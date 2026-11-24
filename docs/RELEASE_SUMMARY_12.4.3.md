# Release 12.4.3 — Summary

Version bumped: **12.4.2.0 → 12.4.3.0** (`A3A/addons/core/Includes/script_version.hpp`).

This release is themed around **air & artillery fairness** (branch `fix/air-artillery-fairness`): making friendly aircraft survivable against enemy AA, and making enemy artillery stop dropping on you without a spotter. The headline item built and verified this session is the **flare/chaff missile decoy**.

---

## Headline: deploying countermeasures now reliably defeats missiles

### The problem
Arma's stock IR-decoy geometry is fragile — enemy missiles routinely flew straight through a flare burst and killed friendly/player aircraft anyway. Countermeasures felt useless.

### How it works now
When a friendly aircraft **ejects a flare/chaff round** — you pressing the countermeasure key, or an AI pilot popping flares when locked up — the game rolls a success chance (`A3U_airFlareDecoyChance`, default **0.9**). On success, any guided missile currently closing on the aircraft is actively **steered into the flares** and misses.

Key behaviours:
- **Deploy-driven, not passive.** Nothing happens unless countermeasures are actually fired. No flares deployed = the missile hits (this is intentional — it rewards active defence).
- **Works on modded aircraft.** Countermeasure detection matches the launcher (`CMFlareLauncher`/`CMDispenserLauncher`), the ammo class (`FlareCore`/`ChaffCore`), *or* the ammo name containing "flare"/"chaff" — so modded rounds like CUP's `CMflare_chaff_ammo` are recognised, not just vanilla.
- **Works for AI pilots too** — the same trigger fires regardless of who's flying.
- **Reliable steering.** The decoy re-pins the missile onto a moving decoy point every 0.1s for 6 seconds, so fire-and-forget seekers that try to reacquire get dragged back off the airframe.

### Verified
Tested in-game on a listen host against a CUP `CUP_M_Stinger_AA`: deploying flares steered the missile off and it missed; not deploying let it hit.

### Separate, automatic rule (unchanged by the above)
**Look-down defeat:** hugging the deck (below `A3U_airJetLockBreakAlt`, default **50 m** AGL) breaks a *jet-fired* missile's lock automatically — this models terrain/ground-clutter masking and does **not** require flares.

---

## Tunable settings — all in one file: `A3A/addons/core/functions/init/fn_initVarUltimate.sqf`

Every Antistasi Ultimate gameplay deviation from stock is now a single named `A3U_` variable in
`fn_initVarUltimate.sqf`. Edit balance there and nowhere else — the function bodies read these at
runtime. Headline air-defence knobs:

| Variable | Default | Meaning |
|----------|---------|---------|
| `A3U_airFlareDecoyChance` | `0.9` | Chance (0–1) that a countermeasure deployment defeats the inbound missile. `0` = vanilla engine behaviour only. |
| `A3U_airJetLockBreakAlt` | `50` | Altitude (m AGL) below which a jet-fired missile loses lock (look-down defeat). `0` disables. |
| `A3U_airDamageAbsorb` | `0.4` | Share (0–1) of each incoming hit absorbed by friendly air so one missile isn't an instant kill. |
| `A3U_decoyTrackTime` | `6` | Seconds the decoy keeps re-pinning inbound missiles. |
| `A3U_decoyBurstCooldown` | `3` | Seconds; collapses one countermeasure burst into a single decoy window. |

The same file also holds the artillery-spotter, overrun-morale, air-crew, and enemy-SAM tunables —
see the comments in `fn_initVarUltimate.sqf` for the full list.

---

## Files changed for the decoy feature
- `A3A/addons/core/functions/AI/fn_decoyIncomingMissile.sqf` — **new**; the active decoy (type-filtered missile scan + continuous re-pin).
- `A3A/addons/core/functions/CREATE/fn_AIVEHinit.sqf` — attaches the `IncomingMissile` (look-down) and `Fired` (deploy-driven decoy) handlers to every `teamPlayer` aircraft, placed so captured/pre-placed/modded airframes all get them.
- `A3A/addons/core/functions/init/fn_initVarUltimate.sqf` — **new**; single home for all `A3U_` tunables (air defence, artillery, overrun, air crew, SAM).
- `A3A/addons/core/functions/init/fn_initVarCommon.sqf` — calls `A3A_fnc_initVarUltimate` (tunables moved out to that file).
- `A3A/addons/core/CfgFunctions.hpp` — registers `initVarUltimate` and `decoyIncomingMissile`.

---

## Rest of the 12.4.3 release (see `ChangelogUltimate.md` for details)
- **Enemy artillery needs a spotter** — reaction-to-kill artillery scales accuracy with how well the enemy side actually knows the killer; unseen = no fire.
- **Enemy AA can't lock you across the whole map** — SAM detections shared for ~30 s instead of 5 min; only radar-equipped enemies receive datalinked targets.
- **Low flying protects you** — SAM lock-on speed scales with altitude; breaking line of sight drops an in-progress lock.
- **Friendly air survives a hit** — damage absorption so a single missile doesn't vaporise the airframe.
- **Friendly AI air crews** — flight-skill boost and sensible cruise height.
- **AI improvements** — patrol/garrison groups attack the nearest *known* threat; DCO-style overrun morale.

---

## Follow-ups / known gaps
- The decoy was verified at a forced 100%; worth a couple of passes at the real 0.9, and against jet-fired/radar AA.
- The friendly-air **damage-absorb** `HandleDamage` handler still sits in the older first-init-only, faction-listed branch of `fn_AIVEHinit` — the same init-gap the decoy handler had. Worth relocating it the same way so captured/modded airframes get it too.
- Optional: expose `A3U_airFlareDecoyChance` (and the other `A3U_` tunables from `fn_initVarUltimate.sqf`) as `Params.hpp` in-game settings.
