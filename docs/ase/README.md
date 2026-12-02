# Adaptive Strategy Engine (ASE)

ASE is a server-side strategy layer for Antistasi Ultimate. It watches what the rebels do, keeps a picture of every region, and answers with responses sized to the threat. It works through upstream mechanisms (`createSupport`, the defence pool, garrisons, convoys), not beside them.

**Status:** Phases 1-8 implemented, Phase 9 (these docs) done, on branch `feature/ase`. The runtime self-test passes 204/204 and the extension's tests 6/6. **Not yet played in a real campaign:** the master switch `A3U_ASE_enabled` stays **off by default** until the in-game checklists in `TESTING.md` pass (D-13). With it off, the game plays exactly as upstream.

## Documents

| File | What is in it |
|---|---|
| `DESIGN.md` | Recon, gap matrix, architecture, data model, every behaviour as implemented, the upstream hooks, and the decisions log (D-1 to D-74) |
| `SETTINGS.md` | All 51 CBA settings: section, default, range, effect |
| `TESTING.md` | The automated self-test, the RPT gate, and one in-game checklist per phase |
| `LLM.md` | The optional OpenRouter advisor: extension build, API key handling, BattlEye |

## What it adds (each system has its own flag)

| System | Flag | In short |
|---|---|---|
| Incidents and response ladder | `A3U_ASE_ladder` | Kills, ambushes, captures, gunfire become incidents. Each gets a proportional response: police, light patrol, heavy QRF, combined arms, HQ raid, each with cost, cooldown and cap. |
| HEAT | `A3U_ASE_heat` | Per-region heat 0-100 with decay and five tiers (Routine to Hunt). Lockdown makes undercover checkpoints stricter; Hunt narrows the search for the rebel HQ. |
| Regional budgets | `A3U_ASE_budgets` | Each region's ledger follows the airports, bases, factories and seaports it holds. Losing them shrinks what the enemy spends there, including upstream supports. |
| Stealth | `A3U_ASE_stealth` | Suppressed kills nobody sees raise no alarm until a patrol finds the body. |
| Police | `A3U_ASE_police` | Town gunfire brings police first. Police sweep the area and escalate to the military only on contact or evidence. |
| Adaptive doctrine | `A3U_ASE_domains` | Five domains (air, logistics, base, COIN, asymmetric) learn from rebel tactics. Each level has its own counter: SEAD, convoy escorts, base detachments, counter-snipers, indirect fire, convoy route avoidance. |
| FPS-scaled patrols | `A3U_ASE_perfPatrols` | Patrol counts follow the worst smoothed FPS of the server and headless clients. |
| Auto-QRF | `A3U_ASE_autoQRF` | A base or roadblock in critical condition calls one QRF. |
| LLM advisor | `A3U_ASE_llm` (off, **locked**, D-74) | Optionally lets a model choose among the planner's legal options. Every failure falls back at once. |

## Turning it on

1. Build as usual (`buildAddons.ps1`; the `ase` addon is in `clientDirs`).
2. In Addon Options → `[Antistasi Ultimate] ASE`, tick **Enable Adaptive Strategy Engine** (server). Then restart the mission.
3. For diagnostics: tick **Debug logging**, then on the server run `[] remoteExec ["A3U_ASE_fnc_debugDump", 2];` and read the `[ASE dump]` lines in the server RPT.
4. The LLM advisor is locked off for now; nothing about it needs setting up. `LLM.md` explains how to unlock it later.

## Footprint in upstream code

There are nine upstream files with an `// ASE hook:` line. Each hook is a variable read that does nothing while ASE is off. They are listed in `DESIGN.md` §9.

Saves use the plugin key `A3U_ASE_state` (schema 1). Data from a newer or unreadable schema is preserved verbatim. The server sends clients three derived values: the lockdown marker list, the doctrine map, and the patrol multiplier. The state itself never leaves the server.

## Known limits

- **Not yet observed in a live campaign:** real dispatches, AI behaviour, headless-client spawns, a real OpenRouter call, and BattlEye on a dedicated server. These are what the `TESTING.md` checklists cover.
- **Design deviations:** where the design assumed something upstream does not have (a UAV support, air convoy escorts, dynamic simulation), ASE uses the nearest existing mechanism. `DESIGN.md` §2 lists them with their decisions.
- **Explosives:** detection covers vehicles only. Infantry killed by mines count as ordinary kills.
