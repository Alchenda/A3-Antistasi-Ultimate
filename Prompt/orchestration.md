# Goal

Build improvements and adjustments to the current Antistasis mod that is located here: C:\Users\Administrator\Documents\GitHub\A3-Antistasi-Ultimate. Here are some of the improvements we would like to make:
- Fix AA jets locking on to the jet/helicopter I am flying from across the map
- Make it so that when friendlies (my team) are using air vehicles they are more effective. They are essentially immeditalye shot down currently.
- Fix flairs/chafe not working
- Fix the accuracy of mortars at bases. Currently they will find you close to 3km and will always be able to drop a mortar on your exact location with minimal vision. It should tie into a spotting network between the AI, so that an enemy AI must have visual of you to be able to get an accruate mortar drop location.
- Bring in the AI logic components of these mods: https://steamcommunity.com/sharedfiles/filedetails/?id=3482637456, https://steamcommunity.com/sharedfiles/filedetails/?id=2825929474&searchtext=DCO, 
  for Arma 3 (current stable branch), from this empty folder, as a CBA_A3-dependent mod built with HEMTT. The bar is top-tier: content that sits next to Bohemia's Apex/Contact assets and RHS without looking out of place, systems as robust as ACE3, and clean on a dedicated server with headless clients. Never placeholder art, never "works in SP only."

# How to work

Architecture first. Before any feature code, write ARCHITECTURE.md:
- ACE3/CBA-style layout: addons/<component>/ with config.cpp, script_component.hpp, XEH_*.sqf, functions/fnc_*.sqf. One component per subsystem: main, common, ui, audio, effects, ballistics, weapons, gear, vehicles, ai, gameplay, modules (Eden/Zeus), compat_*, missions (demo).
- Mod prefix and tag, the CfgPatches dependency graph, the public function API each component exposes, and the CBA events it raises and listens to.
- Locality: what runs on server, client and headless client, a CfgRemoteExec whitelist, and JIP handling. The server decides anything random and broadcasts it. Use the seeded form of `random` only where clients must agree without network traffic.
- Units: metres, m/s, kg. World space is Z-up (ASL/ATL) and P3D model space is Y-up. State this explicitly.
- Performance budget: in a fixed benchmark scenario with a scripted camera path, lose ≤3 fps vs a vanilla baseline. No per-frame handler over 0.1 ms (diag_codePerformance) and no scheduled loops without sleeps. Every model has a full LOD chain (resolution, shadow volume, geometry, fire/view geometry, memory, roadway where relevant) and a minimal section count. Textures are power-of-two with _co/_nohq/_smdi/_as maps and proper rvmats.
- Asset policy: original work, CC0 (Poly Haven, ambientCG), or Bohemia's APL-SA samples with attribution. Never port, rip or derive from other mods or games.
- Failure isolation: optional compat goes in its own PBO with skipWhenMissingDependencies = 1. One broken component must never stop the others from loading.

Build the verification loop before the mod.
1. Static: `hemtt check` and `hemtt build` must be clean, with SQF lint, config lint and missing-file checks passing.
2. In-game: a harness mission plus a `hemtt launch` profile that starts Arma 3 with -filePatching -showScriptErrors -noSplash -skipIntro. It loads a named scenario, waits until ready, and sets a camera preset, date/time and weather. It then takes a screenshot (`screenshot` command) and writes a JSON log line to the RPT (fps, object count, script timings). A host-side script collects the PNGs and parses the RPT into docs/reports/*.json. Any `Error in expression`, `No entry`, `Cannot open`, missing texture/rvmat or `Warning Message` is a fail.
3. Multiplayer: the same scenarios on a local dedicated server with one client and one headless client, with all three RPTs parsed.
Every component ships a showcase scenario on VR, plus one real terrain, that stages just that component. No agent may claim anything it hasn't screenshotted, logged and looked at.

Precondition: this needs a Windows machine with Arma 3, Arma 3 Tools and CBA_A3 (plus ACE3 if compat is in scope). If any of that is missing, build everything that doesn't need it. Mark the in-game gates BLOCKED in docs/STATUS.json and state exactly what to install. Never mark a blocked gate as passed.

Fan out. Use multi-agent orchestration ("ultracode"). One builder agent per component, each owning only its folder. Run in waves ordered by dependency:
(1) ui, audio, effects, ballistics
(2) weapons, gear, vehicles, ai, gameplay, modules
(3) compat, then demo missions (an SP showcase and a 4-player coop on dedicated)
main and common are core: only the integrator agent touches them. Between waves, the integrator applies builders' core-change requests, owns the CfgPatches graph and shared macros, and fixes the seams.

Gauntlet every component. After each builder round, a separate critic agent writes no code. It acts as a brutal art director for content and a senior MP-systems reviewer for scripts. It takes its own screenshots at dawn, noon, dusk and night (with NVG/thermal where relevant), in clear and overcast/rain, in first and third person, and at several distances to exercise every LOD. It checks the API contract, every RPT on every machine, perf against budget, and locality. It scores 0–10 against reference screenshots of vanilla Apex/Contact content and RHS equivalents (systems against ACE3): 10 = indistinguishable from the best DLC, 8.5 = DLC quality with nits, 7 = solid community mod, 5 = placeholder/programmer art. Pass = ≥8.5 with zero errors in any RPT. Below that, the builder gets the ranked issue list and goes again, up to 4 rounds.

Final gate. A whole-mod critic plays both demo missions in SP and on a dedicated server with a headless client. `hemtt release` must produce signed PBOs and a .bikey that a server with verifySignatures = 2 accepts. Then blind judges get pairs of screenshots labelled only A and B (ours vs vanilla DLC/RHS, order shuffled) and say which looks better and why.

/loop until every critic passes. Persist scores, blocked gates and open issues to docs/STATUS.json so each iteration resumes from the weakest component, not from scratch.

# Rules

- Never inflate scores. Report real numbers, failed rounds, blocked gates and what is still missing.
- Never edit another component's folder. Core changes go through the integrator.
- Keep the mod buildable and launchable at all times (file patching on); other agents are testing it.
- MP-safe by default: no client-trusted state, no unrestricted remoteExec, no global variables without the mod tag.
- Do not ask me questions. Make routine decisions yourself, state assumptions, keep going.

Start now.