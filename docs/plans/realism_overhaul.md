# Realism overhaul plan (0.14.x) — owner request 2026-12-15

Goal: push Torque Riot's look (cars, maps, lighting, guns) as close to UE5-level realism as Godot 4.7.2
on Android allows. App size up to 3–4 GB is allowed (owner).

## Version
Owner (2026-12-15): the build that completes this overhaul is **1.0.0**, the official version of the game,
with the highest-end models and graphics reachable, measured against AAA games. Stage builds before it
are 0.14.x; every stage summary says plainly how close it gets to that bar.

## What is realistic
- **No Lumen / Nanite.** Godot has no dynamic GI on phones (SDFGI/VoxelGI are Forward+ only and far too
  heavy for 60 fps on a phone) and no virtual geometry. Even UE5 turns Lumen/Nanite off on Android.
  The realistic ceiling is the look of today's best mobile racers: photo-scanned assets, PBR,
  baked/probe lighting, strong post-processing — not UE5-on-PC.
- **Renderer:** the Mobile renderer stays the default (it is what holds 60–120 fps on phones). It has
  PBR, shadows, reflection probes, glow, tonemapping/grading, MSAA, decals, LightmapGI (baked) and
  custom compositor post effects. Forward+ adds SSR, SSAO, SSIL, volumetric fog, SDFGI: worth a
  separate "Cinematic" comparison APK to measure on the OnePlus 15R, not a default.
- **Assets on the allowlist:** Poly Haven: 522 CC0 photo-scanned models (road barriers, tyres, street
  lamps, barrels, crates, fences, trees, rocks, moon rocks, a service pistol, a bolt-action rifle),
  1003 HDRIs, 876 textures at up to 8K. ambientCG materials. No race-car models: cars stay in-house,
  rebuilt with far more detail.
- **Frame rate:** target 60 fps at HIGH on the OnePlus 15R with adaptive resolution; ULTRA may trade
  resolution for detail. Exact numbers need the phone (Settings → Benchmark).

## Stages (one build + summary each)
1. **Scanned world** (0.14.0): Poly Haven props per theme on the tracks and yard (concrete barriers,
   tyre stacks, street lamps, barrels, crates, fences, trees, rocks, moon rocks), 2K textures (ASTC),
   visibility ranges/LOD, 4K sky HDRIs.
2. **Light and lens** (0.14.1): per-map colour grading, softer/longer shadows on HIGH+, reflection probes
   along the circuits, exposure, lens dirt and bloom tuning, a mobile ambient-occlusion pass (compositor)
   if it measures cheap enough.
3. **Cars** (0.14.2): rebuilt bodies with panel detail, glass, interiors, real headlight/taillight
   emitters, treaded tyres (normal maps), brake discs, metallic-flake paint.
4. **Guns** (0.14.3): scanned pistol/rifle meshes on the roof turret, recoil patterns, muzzle-flash
   lights, shell casings, tracers with travel time, surface-specific impacts, hit markers, layered sound.
5. **Cinematic test APK** (0.14.4): the same game on Forward+ (SSR, SSAO, volumetric fog, SDFGI) as a
   side-by-side install to measure on the phone; adopted per preset only if it holds the frame rate.
6. **Baked lighting** (later): LightmapGI per map/circuit if baking works in the build container.
