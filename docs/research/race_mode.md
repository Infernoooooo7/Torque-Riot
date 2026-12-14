# Race mode research (2026-12-14)

Owner request: a race mode across different maps where you can shoot other players while racing,
"as realistic as a phone allows", with deep research. Owner choices: a **Cup of circuits** (each race is
laps on a track in one map's theme; a Cup chains 3-4 tracks), and a smashed kart **respawns at the
last checkpoint after ~2 s** (no elimination).

## What the sources say, and what we did with it

**Lighting and realism on mobile.** Bake static lighting, use probes for moving objects, keep one
realtime sun shadow, budget reflection probes by count and resolution. Realtime lights, multiple
shadows and GI are the expensive part on phones; the Mobile renderer also caps lights per mesh.
- Track uses the map's existing sun + one box-projected reflection probe (UPDATE_ONCE).
- Night venues (harbor, neon) get lamp posts whose light on the road is a *painted* additive pool
  (one MultiMesh), not a real light: no per-pixel lighting cost.
- The road is cut into 48 m chunks, so if real lights are added later each only touches its stretch.
- Road shader: world-space PBR asphalt (3 samples), painted lines, a rubbered-in darker racing line,
  wetness for rain shifts. No screen-space effects.

**Track geometry.** Flatten the track into few meshes; avoid CSG at runtime; use MultiMesh for
repeated props.
- One ribbon mesh per chunk from a Catmull-Rom centreline (`TrackPath`), barriers as one body per
  side (190 box shapes) drawn as one merged mesh, kerbs as one vertex-coloured mesh, lamps and pools
  as MultiMeshes. Race venues measured 154-167 draws at HIGH (same as the brawl yard).

**Positions and checkpoints.** progress = laps + distance along the lap; key checkpoints must all be
passed for a lap to count (stops "cross the line, reverse, cross again"); respawn checkpoints are
separate and denser.
- 4 key gates per lap; a net count of line crossings keeps progress honest when reversing.
- Respawn checkpoints every 20 m; respawn faces down the track, side by side if several come back.

**Racing AI.** Follow the racing line, slow for upcoming bends; stay near the optimal line.
Rubber-banding keeps races close but reads as "rigged"; Mario Kart weights items by position.
- Bots use pure pursuit on the centreline (never a waypoint they can miss and turn back for), scan
  30 m ahead and brake for bends under 16 m radius. No speed rubber-banding (kept honest for now).

**Combat racing balance.** Play-test after every weapon change; leaders get punished when the pack
behind can always shoot them; quick item use keeps combat flowing; cut weapons that overlap.
- Measured on a 7-bot 3-lap race: first pass gave 3 hits per race (bots hoarded items); then
  carnage at the start (smashes within 4 s). Now: weapons held for 3 s after GO, the pistol needs 9
  rivets per plate in races (5 in brawls), bots use crate items within 5 s and take the pistol only
  on clean close shots: about 48 hits / 25 smashes per 2-minute race, field spread ~20 s.

**Sense of speed.** Responsiveness first, then camera, FOV, blur, audio and trackside references;
radial blur only on boost; blur costs a full-screen pass (optional on mobile).
- Kept: speed-relative FOV kick and camera follow; barriers, kerbs and lamp posts close to the road
  give the speed cues. Next: speed lines on boost (overlay, not a post pass), engine pitch.

## Next steps (planned builds)
1. Cup: 3-4 track layouts, each with its venue; points table across races; podium.
2. Realism: trackside grandstands/marshal posts per theme, tyre walls in hairpins, dust/spray from
   wheels, boost speed lines, grid lights audio.
3. Bot difficulty in the lobby; optional mild catch-up via crate odds by position (not speed).

## Sources
- [Unity: art optimization tips for mobile](https://unity.com/how-to/mobile-game-optimization-tips-part-2)
- [Godot docs: optimizing 3D performance](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html)
- [Godot forum: CSGPolygon3D road performance](https://forum.godotengine.org/t/separating-csgpolygon3d-node-into-different-nodes/76389)
- [Godot Road Generator docs](https://docsearch.algolia.com/mcp/docs/repo/theduckcow/godot-road-generator)
- [Game Bootcamp: racing module](https://seanking11.github.io/gamebootcamp/modules/09-racing)
- [Godot forum: how racing games work out positions](https://forum.godotengine.org/t/how-do-racing-games-work-out-the-positions/11661)
- [Game AI Pro ch. 38: AI in racing games](https://www.gameaipro.com/GameAIPro/GameAIPro_Chapter38_An_Architecture_Overview_for_AI_in_Racing_Games.pdf)
- [Game Developer: rubber banding as a design requirement](https://gamedeveloper.com/design/rubber-banding-as-a-design-requirement)
- [Game Developer: Pure's racing AI](https://gamedeveloper.com/design/the-pure-advantage-advanced-racing-game-ai)
- [Agracer design through playtesting](https://sites.google.com/view/eliasvanbuurengame/agracerdesign)
- [ModDB: combat racer update "Keep it simple"](https://www.moddb.com/news/update-3-keep-it-simple-stupid)
- [Game Developer: Onrush and racing chaos](https://gamedeveloper.com/design/the-stampede-how-i-onrush-i-harnesses-the-chaos-of-a-racing-battle)
- [Steam: Beach Buggy Racing 2 catch-up discussion](https://steamcommunity.com/app/1230800/discussions/0/3111395750231217392)
- [PlayStation Blog: Fuel Overdose design](https://blog.eu.playstation.com/2012/12/21/fuel-overdose-under-starters-orders-on-psn-today/)
- [CHI 2024: design space of player balancing](https://doi.org/10.1145/3613904.3642441)
- [How to make a racing game feel fast](https://www.itechguides.com/how-to-make-a-racing-game-feel-fast-and-responsive/)
- [Operation Sports: why speed is hard to capture](https://www.operationsports.com/why-is-speed-so-hard-to-capture-in-racing-games/)
- [80.lv: faking extreme speed](https://80.lv/articles/see-how-you-can-fake-extreme-speeds-in-unreal-engine-5)
