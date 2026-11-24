# Release 12.4.3 — Summary

Version bumped: **12.4.2.0 → 12.4.3.0** (`A3A/addons/core/Includes/script_version.hpp`).

This release is themed around **air & artillery fairness** (branch `fix/air-artillery-fairness`): making friendly aircraft survivable against enemy AA, and making enemy artillery stop dropping on you without a spotter. The headline item built and verified this session is the **flare/chaff missile decoy**.

---

## Headline: deploying countermeasures now reliably defeats missiles

### The problem
Arma's stock IR-decoy geometry is fragile — enemy missiles routinely flew straight through a flare burst and killed friendly/player aircraft anyway. Countermeasures felt useless.

### How it works now
When a friendly aircraft **ejects a flare/chaff round** — you pressing the countermeasure key, or an AI pilot popping flares when locked up — the game rolls a success chance (`A3A_airFlareDecoyChance`, default **0.9**). On success, any guided missile currently closing on the aircraft is actively **steered into the flares** and misses.

Key behaviours:
- **Deploy-driven, not passive.** Nothing happens unless countermeasures are actually fired. No flares deployed = the missile hits (this is intentional — it rewards active defence).
- **Works on modded aircraft.** Countermeasure detection matches the launcher (`CMFlareLauncher`/`CMDispenserLauncher`), the ammo class (`FlareCore`/`ChaffCore`), *or* the ammo name containing "flare"/"chaff" — so modded rounds like CUP's `CMflare_chaff_ammo` are recognised, not just vanilla.
- **Works for AI pilots too** — the same trigger fires regardless of who's flying.
- **Reliable steering.** The decoy re-pins the missile onto a moving decoy point every 0.1s for 6 seconds, so fire-and-forget seekers that try to reacquire get dragged back off the airframe.

### Verified
Tested in-game on a listen host against a CUP `CUP_M_Stinger_AA`: deploying flares steered the missile off and it missed; not deploying let it hit.

### Separate, automatic rule (unchanged by the above)
**Look-down defeat:** hugging the deck (below `A3A_airJetLockBreakAlt`, default **50 m** AGL) breaks a *jet-fired* missile's lock automatically — this models terrain/ground-clutter masking and does **not** require flares.

---

## Tunable settings (in `A3A/addons/core/functions/init/fn_initVarCommon.sqf`)

| Variable | Default | Meaning |
|----------|---------|---------|
| `A3A_airFlareDecoyChance` | `0.9` | Chance (0–1) that a countermeasure deployment defeats the inbound missile. `0` = vanilla engine behaviour only. |
| `A3A_airJetLockBreakAlt` | `50` | Altitude (m AGL) below which a jet-fired missile loses lock (look-down defeat). `0` disables. |
| `A3A_airDamageAbsorb` | `0.4` | Share (0–1) of each incoming hit absorbed by friendly air so one missile isn't an instant kill. |

Other in-code constants you can tweak:
- Decoy tracking window: **6 s** (`fn_decoyIncomingMissile.sqf`)
- Per-burst cooldown: **3 s** (`fn_AIVEHinit.sqf`, `A3A_decoyCooldown`)

---

## Files changed for the decoy feature
- `A3A/addons/core/functions/AI/fn_decoyIncomingMissile.sqf` — **new**; the active decoy (type-filtered missile scan + continuous re-pin).
- `A3A/addons/core/functions/CREATE/fn_AIVEHinit.sqf` — attaches the `IncomingMissile` (look-down) and `Fired` (deploy-driven decoy) handlers to every `teamPlayer` aircraft, placed so captured/pre-placed/modded airframes all get them.
- `A3A/addons/core/functions/init/fn_initVarCommon.sqf` — the air-defence tunables.
- `A3A/addons/core/CfgFunctions.hpp` — registers the new function.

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
- Optional: expose `A3A_airFlareDecoyChance` as a `Params.hpp` in-game setting.
