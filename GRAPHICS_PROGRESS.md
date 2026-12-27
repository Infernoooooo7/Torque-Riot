# Graphics upgrade: 12 effects

The owner's brief (2026-12-24): realistic, cinematic, 60 fps on a mid-range phone, one effect at a time in this order,
every effect behind LOW / MEDIUM / HIGH, no change to gameplay, physics or networking.
**Stop after 4, 8 and 12: say what to check on the phone and wait for the go-ahead.**
After effect 4 the owner wrote (2026-12-24, 21:02 UTC): "Keep working even after this finishes alr, I'm going to bed". So the work goes
on past the stops; what to check on the phone is still written down each time (MANUAL_TESTS.md, PHONE-2140 for effects 1 to 4).

Engine: Godot 4.7.2, **Mobile renderer** (Vulkan), Android only. Applies to both games: RIOT and REDLINE.

## Where it stands

| # | Effect | On Android's Mobile renderer | How it is done here | State |
|---|---|---|---|---|
| 1 | ACES film tone | supported | engine ACES + correction in `data/film_tone.tres` | **done** |
| 2 | Roughness | supported | packed AO/roughness/metal textures, clearcoat, probes | **done** |
| 3 | Normal maps | supported | two-channel normal maps, detail normal fading out by 15 m | **done** |
| 4 | Sun shadows | supported (PCF; no contact-hardening PCSS) | 2 cascades HIGH, 1 LOW; far shade on the road baked | **done** |
| 5 | Ambient occlusion | **SSAO not supported on Mobile** | baked into ground, walls, cars and props + a soft shadow under each car; no SSAO at any level | **done** |
| 6 | Procedural noise | supported | one baked 512 RGBA texture, read at two scales; it also hides the tiling of every ground | **done** |
| 7 | Bloom | supported, but the picture buffer stops at brightness 2.0 | screen glow on dark maps only; lamps and pickups carry a soft light of their own on every map | **done** |
| 8 | Fresnel rim | supported | in the paint of every car and on crates, shields and bolts; a short flash on boost, nitro and shield | **done** |
| 9 | Fog look | volumetric fog not supported (and not wanted) | haze in the sky's colour, mist cards and valley sheets, light shafts over baked patches of sun | **done** |
| 10 | Subsurface scattering | screen-space SSS not supported (and not wanted) | wrapped diffuse, sun through leaves with a thickness mask, warm shade on skin | **done** |
| 11 | Water caustics | yes (one additive lit pass, no new picture) | shared noise picture read twice along the sun, min() of both | **done** |
| 12 | Planar reflection | no built-in one, no oblique clip plane | second camera under the surface in a small SubViewport, seeing a layer of its own, HIGH and up | **done** |

Also not available on Mobile: SSR, SSIL, SDFGI, auto exposure (exposure is fixed per map, as asked), TAA, FSR.

## Measuring the frame time

- **On the phone:** Settings > Graphics > Speed test. *Effect costs* switches each effect off and on in one still view and
  shows its price in milliseconds (GPU time where the driver tells it). *Benchmark* drives for 60 s and shows the average,
  the slowest 1 %, and GPU / CPU milliseconds. 60 fps leaves 16.7 ms. Both end up in *Copy phone report*.
- Before/after: run *Effect costs*; "off" is before, "on" is after. New effects add a line to `EffectCost.EFFECTS`.
- **Here:** the software renderer's times say nothing about a phone. Pictures and their light are compared with
  `res://tools/gfx/compare.tscn` (see the top of `compare.gd`): same view, effect off and on, mean / dark / bright / clipped.

## Shaders are prepared once after each update

Found while checking effect 4: on a first start (no shaders stored yet) the game could freeze for good after tapping RIOT. It is a bug
in Godot 4.7.2's Mobile renderer ([#123060](https://github.com/godotengine/godot/issues/123060), fixed in 4.8 by
[#123312](https://github.com/godotengine/godot/pull/123312)): the main thread waits for a new shader while holding a lock that the
workers need for the pipelines queued before it. It takes at least as many waiting pipelines as workers. Seen here every time with
4 workers, never with 6 or more. Every new shader makes it likelier, so this brief needs it out of the way.

- `src/gfx/shader_prep.gd` compiles every shader once after an update: started, then taken by the workers, only then used. In that order
  the wait always ends. The engine keeps the results in `user://shader_cache` and never waits for them again.
- `src/ui/prep_page.tscn` shows the bar. `user://graphics_ready.cfg` remembers the version. If a shader ends the game there, or the work
  stands still for 10 s, the page is skipped until the next build, and the phone report names the shaders it was at.
- `data/shader_deck.tres` lists the shaders: every `.gdshader` in `src/`, and the switches of every engine material the test robot met.
  **After adding or changing a material run `scripts/build_shader_deck.sh`** (a unit test says when), then `scripts/check_shaders.sh`:
  a first start, then the robot plays on and nothing new may be compiled.
- **No script may `preload` a model** (a unit test says so): it would be read with the autoloads, before the page with the bar, and its
  shaders compiled in the dangerous order. The harbor's three models did that; with two workers the game stood still at the start.
- Checked on 2026-12-24 with a real renderer on HIGH: all menu pages, 14 RIOT maps, 5 cups, 20 circuits, 6 REDLINE tracks, the arcade modes
  and Free Ride compile nothing after a first start; first starts with two and with four workers end (`WORKERS=2`). The longest
  standstill in the first match fell from 12.5 to 1.7 s in RIOT and from 3.5 to 0.3 s in REDLINE (this machine is slow; a phone is not).

## Order of giving things up when fps drops below 60

Planar reflection, SSAO (none), fog cards, bloom passes, shadow distance.
Since brief 2: planar reflection, light beams (with the fog cards), things beside the road (density and distance), bloom, then shadows and texture size.
In the game: `relief` in `data/graphics_presets.tres`, one step at a time when a race stays slow. The lamps' own shadows go with
the fog cards; no sun shadows at all is the very last step. Edge smoothing (MSAA to FXAA) and the shadows' filter are given up
too, but only when the race is over: they need new pipelines, and the picture would stand still meanwhile.

## Pipelines (2026-12-24)

A pipeline is a shader made ready for one kind of mesh and picture. Building one takes a phone long enough to see.
- **Setting the sun shadow's filter throws every pipeline away in Godot 4.7.2, even when it is the same filter.** The game did so
  whenever graphics were applied, also in the middle of a race that was already too slow. Now it is set only when it changes
  (`GraphicsSettings._filter_shadows`). Nothing else of 18 settings tried does that; MSAA needs its own set once.
- With its last material a shader goes, and its pipelines with it: each match built the same 400 again. `ShaderKeep` holds one
  material of every look for the session: all of them after the first start, one a frame in the menus on later ones.
- Kept pipelines take memory. Above 1000 (`GraphicsSettings.MOST_PIPELINES`, about four maps on HIGH) all go in the dark between two
  screens. The phone report says after each match how much memory the game takes and how many pipelines are kept.
- Harbor four times in a row, HIGH, software renderer: opening the second match took 28 s before and 16 s now, the fourth 28 and 13.
- `tools/robot` prints the counts after each match. Add `--steady`, or this slow machine gives effects up and skews them.

## Notes per effect

### 1. ACES film tone (2026-12-24)
- One place: `src/gfx/film_tone.gd` (`FilmTone.dress / expose / apply`), values in `data/film_tone.tres` (inspector).
- Order in the engine: linear HDR picture > glow > exposure > ACES > contrast, colour LUT > HUD drawn on top.
- Exposure is each map's own number (`exposure` in `data/maps`, `data/redline/worlds`, `data/redline/times`).
- ACES makes things darker and harder. Corrected with gain 0.72 (the engine's ACES brightens by 1.8 first), contrast x0.9,
  saturation x0.96 and a lifted toe of 0.05 in the colour LUT. `tonemap_white` = exposure x 2.0, the most the buffer holds.
- Measured on 19 views against the old AgX look: mean light -2 % to +8 %. Crushed to black: the same or less, except
  volcano (5.7 > 6.1 %). Blown to white: within 0.1 % everywhere, except winter (1.0 > 1.4 %) and Glacier Pass's
  snow (12.1 > 9.4 %, better).
- Setting: `aces` on every level. `aces=false` is the old look, kept for the cost test.

### 2. Roughness (2026-12-24)
- Packed maps: `tools/textures/pack_orm.py` makes `<name>_1k_orm.jpg` for the 17 scanned ground and wall materials
  (red AO, green roughness, blue metal; linear; 512; mipmaps). The import turns relief too fine to see into roughness, so
  distant ground doesn't sparkle. The separate AO and roughness files no longer ship: one texture read instead of up to three.
- Values: `data/surfaces.tres` (inspector), sent to every shader at once by `src/gfx/surface_values.gd`: dry asphalt
  0.8-0.95, wet film 0.28, puddle 0.10, clear coat 0.05-0.15, how strong and how large the smudges are.
  Tyres 0.9 and bare metal 0.3-0.4 are in `src/redline/cars/materials.gd`, `src/kart/car_materials.gd`, `data/garage.tres`.
  Left outside the ranges on purpose: matte, satin and chrome finishes, which the player picks for that look.
- `src/shaders/surface.gdshader`: one shared shader for stone, concrete, earth, snow and painted steel in RIOT. It skips the
  sides that don't face, so flat ground reads a third of the textures the engine's three-sided material did.
- Smudges and wiped patches on the lacquer (`src/redline/cars/paint.gdshader`) raise its roughness inside the clear-coat
  range and dull the mirrored surroundings a little.
- Reflection probes were already there (MEDIUM and up).
- Setting: `surface_maps`, off on LOW (constant roughness, no smudges), on from MEDIUM.
- Compared old and new on 6 views, dry and rain: mean light within 2 %, rain on Sakura +5 % (the wet ground mirrors more).
- Found on the way: Costa Alta's and Crown City's grass asked for a relief map the APK left out; it ships now. And a fifth of the
  points round the feet of Red Mesa's rock towers hung in the air; they reach the ground now.

### 3. Normal maps (2026-12-24)
- Fixed: road pictures are laid by the compass (world x and z), but their bumps were lit along the road's own direction, so on
  every road not running due north the light came from the wrong side. `src/shaders/relief.gdshaderinc` leans the surface
  along the picture's own axes; all three ground shaders and the barriers use it.
- Imports checked by a test: linear, mipmaps, green up (OpenGL, as Godot wants). Format on the phone: **ETC2 RG11, not ASTC**.
  It gives the two channels a normal map needs 8 bits per pixel, the same size as ASTC 4x4, each channel packed by itself.
- Strengths in `data/surfaces.tres`: 1.0 for the maps (the road was at 1.7), 0.6 for the asphalt's second, finer layer, which
  is gone by 15 m. No seams: every layer is laid by position. Shimmer: roughness mipmaps (effect 2) and mipmapped normals.
- New relief: concrete barriers and tunnel walls in REDLINE (to 45 m), grooves in REDLINE's tyre treads, a fine peel and a slow
  wave in the lacquer of the cars, so what they mirror is no longer glass-flat. RIOT's tyres and stone had theirs already.
- Setting: `normal_detail` 0 none, 1 maps only (LOW), 2 also the fine layer and the lacquer (MEDIUM and up).
- Compared none and full on 4 views: mean light within 0.2 of 255, no more clipping. It is a close-up effect.
- The models made here (`tools/models/build_models.gd`) had their normals smoothed across every edge, so flat plates shaded like
  balloons: Scrap Kart, shipping container, gantry crane, floodlight tower. They have true normals now; a test checks it.
  The containers' walls, doors and roofs are pressed steel sheet with sloped flanks instead of a box with ribs, and Scrap Kart has a
  real tyre on a dished steel wheel. The crane's import must stay uncompressed: Godot's mesh compression bends its normals.

### 4. Sun shadows (2026-12-24)
- One sun per map, one place for it: `src/gfx/sun_shadow.gd`, values in `data/sun_shadow.tres` (inspector): bias, normal bias, blur,
  cascade split, where the shadows fade.
- Levels (`data/graphics_presets.tres`): LOW 1 cascade, 30 m, 1024. MEDIUM 2 cascades, 45 m in RIOT and 60 m in REDLINE, 2048.
  HIGH 2 cascades, 60 and 80 m, 2048 (was 4096 and 102 m in REDLINE). ULTRA and above keep their larger maps.
  Soft PCF on every level. LOW had no sun shadows in RIOT and hard, longer ones in REDLINE.
- Baked: `tools/gfx/bake_sun.tscn` works out where the sun reaches the road, for every circuit and hour, from the things that
  cast a real shadow (23 small grey pictures, 188 KB). Beyond the real shadows the road uses them, so a mountain's or a tower's
  shade doesn't appear as you drive up to it. **Run it again after moving scenery on a circuit**; a test compares Red Mesa.
  The baked shade takes away the sun's light only (`light()` in `road.gdshader`), exactly as a real shadow does.
- Not baked: full lightmaps of the scenery. They would not fit the APK's size limit. Walls and ground next to the road have
  baked corner shading and get real shadows near the camera only. RIOT's yards are small enough for real shadows.
- Rain, snow and petals no longer draw into the shadow map.
- Checked: against 300 m of real 8192 shadows the road looks the same. No dark dots, and cars' shadows start at the tyres.
  With a still view, edges don't move by a single level between frames; while the view widens with speed the change is too small to matter.
- Setting: "Sun and moon shadows" (`moon_shadows`), which now works in REDLINE too.
- Found while looking at the result: in rain or fog the sun's disc still mirrored in the wet road as if the sky were clear; clouds
  now hide it (`cloud_glint` in `data/weather.tres`). Tyres and black trim reflected 0.2 to 1 % of the light, too black to show
  effect 3's grooves; they now have real values (rubber 3-4 %, plastic 2 %), in RIOT's far-away cars too.

### 5. Ambient occlusion (2026-12-25)
- Mobile has no SSAO (it needs a buffer of normals that this renderer doesn't draw), so nothing is measured on the screen: every bit
  is baked and costs a texture read or nothing. No black outlines can appear, and the shade doesn't crawl.
- Values: `data/shade.tres` (inspector): how dark and wide a wall's foot is, the size and fade of the shadow under a car, how much
  the hidden sky counts (0.75), how much of the sun's light the shade may take (0.3).
- **REDLINE's roads:** `tools/gfx/bake_sun.tscn` now also works out how much sky each spot of a lap sees past barriers, houses, trees and
  bridges, into the alpha of the sun pictures (+41 KB in all). `road.gdshader` darkens with it; barriers darken towards the ground.
- **RIOT's yards:** `YardFrame` writes the same into the alpha of the floor's light picture when the map is built.
- **Walls and cover:** `BakedAO` lays a soft strip round everything that stands on the ground. It used to multiply, and Mobile can't fade that
  into fog: far walls stood on hard black lines in every fog. It is black with an alpha now: the same darkening, and it clears.
- **Cars:** `tools/models/bake_shade.gd` casts rays from every corner of the nine RIOT cars and keeps the result in their vertex colours,
  far-away versions too (REDLINE's cars had theirs). Long faces are cut where the shade changes. The shape is the same.
- **Props:** the 23 scanned props read the occlusion from the packed picture they already carry.
- **Under each car:** a soft shadow of its own outline, on every level. It fades as the car leaves the ground and is back when it lands.
- Settings: "Shade in corners" (`occlusion`, on at every level) and "Soft shadow under cars" (`blob_shadows`), both in *Effect costs*.
- Compared off and on, HIGH: mean light -1 to -5 %, most between Crown City's towers. Crushed to black within +0.8 % everywhere.
- The two circuits with the most triangles went over their budget at first; the strips' falloff moved from triangles into a gradient.

### 6. Procedural noise (2026-12-25)
- One picture for both games: `assets/textures/noise/noise.png`, 512 x 512, baked by `tools/textures/bake_noise.py`. Red, green, blue: Perlin
  noise with 4, 6 and 3 lumps across; alpha: Voronoi, how far the nearest border between two cells is. It repeats without a seam. Before,
  the phone worked out two smaller pictures at every start; that is gone.
- `src/shaders/noise.gdshaderinc` reads it in world space at two scales: 74 m, and 12 m turned by 32 degrees, so the two grids never line up.
- Values: `data/surfaces.tres` > Weathering: colour swing 13 %, roughness swing 0.2, dirt, cracks.
- **Colour and roughness:** roads, yards, walls, ramps, cover and barriers of both games, so the sun's shine changes from patch to patch.
- **Cracks:** a thin net where the ground is worn (they used to be black snakes along one contour line of the noise). None on snow, sand or metal.
- **Dirt:** in the colour of the place, towards the edges of the road and up the foot of walls and barriers. **Puddles** use the same noise.
- **No visible tiling:** seen from above, RIOT's desert, volcano and jungle floors lay there like tiles, a picture every 4.5 m. `noise_shift()` moves
  the picture from patch to patch (1-2 m each), relief and roughness with it. It replaced the second read that used to hide the tiles on
  REDLINE's roads and RIOT's yards, so it costs nothing there; RIOT's circuits pay one more read from MEDIUM up.
- Setting: "Dirt and cracks" (`weathering`): off on LOW (the colour swing stays, it is free), on from MEDIUM; in *Effect costs*.
- Compared off and on, HIGH: mean light within 1 %, crushed to black within +0.2 %, dry and in rain. The comparing tool itself had let the
  resolution drift between two pictures; it is locked now, and `--high=55` looks down from above to show repeats.

### 7. Emissive bloom (2026-12-25)
- **The limit:** Mobile's picture stops at brightness 2.0, and in the sun a white wall or snow is there too, so by day no threshold can tell
  them from a lamp. The engine's glow also averages blocks of 4x4 pixels first: a lamp ten metres away is lost in that.
- **So there are two parts.** The screen glow (threshold 1.0-1.4 after exposure, always 10 % over the whitest thing in the map's light and
  5 % over plain white writing) runs on dark maps: night, both neon maps, harbor, volcano, galactic, underwater. By day it is off, which saves
  its passes. And every lamp, crate and shield has a **soft light of its own** (`src/gfx/halo.gd`, `src/shaders/lamp_halo.gdshader`), on every map
  and level: a card that faces you, brighter at night, swallowed by fog. One draw per car, the ribbons behind a fast REDLINE car's
  tail lamps in the same draw; one draw for all the lamps of the traffic.
- Values: `data/bloom.tres` (inspector): threshold, strength, reach, the halos by day and night, the energy of flames (3), crates and shields (4).
  Head lamps, brake lamps, start lights and neon were already between 2 and 6. `data/maps/*.tres` > `white`: the whitest thing on that map.
- **Brake lamps** flare while you brake and **flames** burn with the boost, in both games: RIOT's boost was a few orange dots, it now has
  REDLINE's flame at each car's own exhaust, in the colour of the drift that earned it.
- White paint under a street lamp levels off below plain white (`src/shaders/lit.gdshaderinc`), so lane marks never glow. Neon lines on towers are
  thinner than a pixel from afar; their light spills over the wall beside them instead.
- Crates and shields had turned almost white in ACES by day: their light is deeper now and stays green and cyan.
- The HUD is drawn after the glow.
- Settings: "Glow" (off on LOW; MEDIUM 3 passes, HIGH 4, above 5) and "Light round lamps" (on at every level); both in *Effect costs*.
- Compared off and on, HIGH: mean light +0.2 to +4 %, most in Neon Bay; also looked at in rain, in fog, on LOW and on the menu pages.

### 8. Rim light (2026-12-25)
- `pow(1 - N.V, power) * colour * intensity` in one shared include (`src/shaders/edge.gdshaderinc`; a "rim" is part of a wheel in this code, so it
  is called *edge* there). Values in `data/edge_light.tres` (inspector): **power 4, intensity 0.3** by day, 0.26 by night, 70 % the sky's own colour.
  Every map sends its sky's haze colour, and in fog or a storm the colour of that.
- On every car: RIOT's nine own bodies, all REDLINE cars (also as RIOT cars) and the paint of ordinary traffic. Not on glass, tyres and black parts.
- **So that it never looks plastic or outlined:** none in the car's own baked shade, under the sills or on the black roof; a white car gets 15 % of it,
  because its edges are as bright as the sky already. Twice the strength was tried: red paint turned milky.
- **Pickups** (crates, shields, bolts): their own colour, strength 1, power 2, so they gleam as they spin. REDLINE has nothing to pick up.
- **Flash:** 0.45 s along the edges in the colour of the flame when a drift pays off (RIOT) or the nitro starts or steps up (REDLINE), and cyan when a
  shield is raised or picked up (`EdgeFlash`). Seen on every player's car, over Wi-Fi too: it follows the state each phone has anyway.
- RIOT's own bodies got a shader of their own for this (`src/kart/car_paint.gdshader`): one for all finishes and for the scrap kart's rusty panels, where the
  engine's material needed four, and one picture read per metal flake instead of three. Before/after pictures match.
- Setting: "Rim light" (off on LOW), in *Effect costs*.
- Seen on the way: a picture tool that skips the "Preparing graphics" page froze twice on night maps right after the shaders changed: the engine bug
  above. The page is what keeps it out of the game, so the shader list must be rebuilt after every change.

### 9. Volumetric fog look (2026-12-25)
- No ray marching: distance fog, soft cards and added light. Values in `data/mist.tres` (inspector), how much mist a map has in its own file (`mist`).
- **Haze:** by day 45 % of its colour is read from the sky behind it, so far hills fade into the sky they stand against; it lights up a little towards the
  sun, but only where a map's fog leaves the sky alone (on Volcano that glow washed the whole sky pale). The engine's height fog is not used: on
  Mobile it ignores the distance, so it would grey the road under your own car. Mist does that job.
- **Mist** (`src/shaders/mist.gdshader`): cards that turn to the eye, drifting noise, foot and edges soft: the hard line where the harbor's old cards met
  the ground is gone. RIOT: a ring round every arena but the two without air. REDLINE: banks at the foot of the slopes and over the water,
  55 m or more from any barrier. In tunnels and galleries a thin sheet every 26 m in the colour of the lamps (8 % at most).
- **Valleys** (`src/shaders/mist_low.gdshader`): one sheet over the low ground, found from the terrain itself; it thins to nothing before a slope and
  stays at least 4 m under the road.
- **Light shafts:** `tools/gfx/find_beams.tscn` looks in the baked sun of every lap for patches of light between two shades and puts a shaft over
  each, so light always lands where the road is lit. None at night or in a storm. Run it again after `bake_sun.tscn`.
- **Overdraw:** all banks of a world are one draw (60 cards at most), a card fades out from 46 to 16 m before the eye, nothing covers road or cars.
- Settings: "Mist", "Haze in the sky's colour", "Light shafts" (all off on LOW, on from MEDIUM); each has its row in *Effect costs*.
- Debanding was tried on night skies: no difference in the picture, left off.

### 10. Subsurface scattering (2026-12-25)
- No screen-space pass. Values in `data/soft_light.tres` (inspector); the sun's direction reaches every plant as one global (`leaf_sun`).
- **Plants** (`src/shaders/leaf.gdshaderinc`: trees, grass, bamboo, kelp, ferns, and a little in flags): light wraps round them (the engine's own
  `diffuse_lambert_wrap`), and with the sun behind them the thin parts glow in their own deep colour. The thickness mask costs no picture: a
  crown is thick in its middle and thin at its edge, a blade of grass thin at its tip. Near things in the sun's shadow don't glow.
- **Skin:** wrapped light and a warm red edge to its shade. **No car in either game shows a driver**, so this is on the spectators and on Crown
  City's walkers, who wear the spectators' shader now (their faces used to take the colour of their shirts).
- Setting: "Sun through leaves" (off on LOW), in *Effect costs*. The wrapping is free and stays on.

### 11. Water caustics (2026-12-25)
- Only where something lies under water: RIOT's **Underwater** map, as an arena and as a circuit. The lakes and seas of the other maps can't be
  looked into, so they get none (REDLINE has no such place at all).
- One more pass over floor, coral, walls, ramps and the sea bed (`src/shaders/caustics.gdshader`, `src/gfx/water_light.gd`, values in
  `data/water_light.tres`). It adds sunlight and nothing else, so it stops where a shadow falls, and goes out in a storm, a cloud of silt or a blackout.
- The picture is the Voronoi channel of the shared noise: no new file. Read at 26 m and 19 m, at two speeds, the darker of both, thrown along the
  sun; fades with depth and distance. Dark asphalt throws back 0.3 of it (`on_road`).
- Red, green and blue part at the lines on HIGH and up only (three times the reads). The cars don't wear it: that would be a draw per part.
- Setting: "Light under water" (off on LOW), in *Effect costs*. `compare.gd` can now dress a circuit: `race/reef_run/underwater`.

### 12. Planar reflection (2026-12-25)
- **What it is**: `FlatMirror` (src/gfx/flat_mirror.gd, values in data/flat_mirror.tres): a second camera below one flat surface, 0.4 of the
  screen's width and height. Surfaces, one at a time: RIOT's wet yards and wet circuits (always on neon and neon_bay and harbor, others in
  rain), and REDLINE's lakes and rivers (Glacier Pass, Sakura Heights, Crown City, Neon Bay), only while the water is in sight.
- **No oblique clip plane in Godot**: the camera only sees render layer 12, and only what stands above the surface is on it: cars, cover,
  billboards and walls in RIOT; land, peaks and bridges in REDLINE. A lake's bed is flattened to the water line by terrain.gdshader when
  that camera draws it (`flat_y`).
- **No shadows, no film**: the sun doesn't cast from that layer (measured: 0 shadow draws), own environment without glow, tone or grade.
- **In the shader**: flat.gdshaderinc, read by yard, race_road and water. Ripples bend it, rough ground draws it out, Fresnel and wetness
  blend it over the baked fronts and the sky, which stay where it saw nothing. Water is calmer where it mirrors.
- **Cost** (HIGH): 27-66 more draws in a frame, in a picture with 1/6 of the pixels. It is the first thing given up when fps drops.
- **LOW and MEDIUM**: reflection probe and baked fronts, as before. **Left out**: the rough sea of Costa Alta (no flat surface),
  REDLINE's roads (they climb and bank, so no one plane fits), the garage floor (it has its own mirror already).
- **Look at it**: `tools/gfx/compare.tscn` with `flat_mirror=false|true`; `--lake=15` looks across the water, `--mirror` saves what the
  second camera sees and prints its draws.

## What to check on the phone after 9-12
See MANUAL_TESTS.md, PHONE-2160.

# Brief 2: six more effects

The owner's second brief (2026-12-26), for both games: improve what is there, never a second copy; Low/Medium/High; one at a time, in order;
no change to gameplay, physics or networking. **Stop after 2, 4 and 6: say what to check on the phone and wait for the go-ahead.**

| # | Effect | On Android's Mobile renderer | How | State |
|---|---|---|---|---|
| 1 | Instanced roadsides | MultiMesh, mesh LODs and visibility ranges supported; range fades would need dithering or blending | things shrink away in the vertex shader instead | **done** |
| 2 | PBR texture sets | supported: ASTC 4x4 for colour and packed maps; bumps in ETC2 RG11 (same size, cleaner channels) | full sets for road, concrete, stone, metal, rubber, paint, grass, rock in both games | **done** |
| 3 | Planar light and reflections | no built-in planar reflection, no SSR | improve `FlatMirror` (HIGH), probes below, baked light pools | waits for the owner |
| 4 | Emissive bloom | supported, picture buffer stops at brightness 2.0 | improve the glow and the lamps' own halos | waits |
| 5 | Light beams | volumetric fog not supported | improve the additive cones and shafts | waits |
| 6 | Colour grading | supported (LUT after the tone mapper) | improve `grading` | waits |

### B2-1. Roadsides by GPU instancing (2026-12-26)

- `src/gfx/roadside.gd` sows `data/roadside/<place>.tres` along a circuit (6 REDLINE worlds, `race_<map>` for the 14 RIOT maps). Each
  `RoadsideKind` has its number per 100 m, band behind the barrier, size, tints, slope limit, patch size and cover (density mask), group,
  sink, lean, sway and reach: all in the inspector.
- The layout follows from `layout_seed` alone: never from the phone, the quality level or what else was built (a test compares two).
- What: 8 plants from CC0 scans in one 1024 atlas, 11 solid things (rocks, stones, log, blocks, tyres, barrels, crates, bags, cones, plastic
  barriers, rubble) of 28-326 triangles sharing one 1024 set. Two materials for everything.
- One MultiMesh per kind and 80 m of road (150 m in RIOT); all plants of a stretch are one draw. Stretches are culled whole, solids have
  LODs in the mesh, and every thing shrinks to nothing over the last quarter of its reach. No shadow pass.
- **No colliders, on purpose:** all of it is behind the barriers, where no car can go (tests measure it), so hits cannot differ between phones.
- Clear of every stretch of road, tunnels, bridges, water, buildings, stands, grid and crates.
- Trees were instanced already; all kinds of trees.png are now one draw per square instead of one per kind.
- Levels: `prop_density` LOW 0.35 / MEDIUM 0.6 / HIGH 1, `prop_reach` 0.5 / 0.75 / 1. Effect costs: "Things beside the road".
- Worst view on MEDIUM at night, before -> after: Costa Alta 170 -> 151 draws, Glacier Pass 156 -> 152, Red Mesa 187 -> 196, Sakura 218 -> 204
  (limit 220); triangles +0 to +13,000 (limit 450,000). RIOT circuits stay within 230 draws and 280,000 triangles after slimming five heavy scans.
- Streets in Neon Bay and Crown City gain least: three quarters of Neon Bay's road is raised, with nothing beside it to stand on.

### B2-2. PBR texture sets (2026-12-26)

- Sets (colour, bumps, packed AO / roughness / metal). Poly Haven, CC0: asphalt `asphalt_track` (REDLINE), `asphalt_02` (RIOT); concrete
  `concrete_block_wall`; stone `castle_wall_slates`, `sandstone_cracks`; metal `rusty_metal_02`; grass `aerial_grass_rock`; rock `dark_rock_02`,
  and nine more grounds. Drawn here: tyre and brake disc (`build_car_textures.gd`), tread and lacquer (`tools/textures/car_sets.py`).
  Every source with its author: CREDITS.md, `assets/licenses.json`.
- New use: REDLINE's concrete and stone walls, arches and hillsides had one fixed roughness; they read their packed maps now, and grass its bumps
  (to 90 m). REDLINE's tyres have a moulded tread instead of drawn lines. Paint of both games: peel, wave, wiped film, hairlines and dust from one
  set, two reads where REDLINE's paint took four of the noise picture.
- **No light in the colours:** `tools/textures/unlight.py` measures how far a colour follows its occlusion map and divides that out; seven pictures
  needed it (coral, leaves, moon, sandstone, slates, burned ground, asphalt_02). A test measures all of them.
- Colour in sRGB, all else linear: a test reads every shader. Mipmaps everywhere; bumps too fine to see become roughness.
- Sizes: road and cars 2K, now with the road's packed map; props 1K (they were 2K). Hillsides stay 4K: one picture covers 12-18 m, less sharp
  per metre than the road. Road and walls: 510-1230 picture points per metre.
- Levels: packed maps, tufts and film from MEDIUM up (`surface_maps`), bumps on all. Effect costs: "Roughness maps and smudges".
- Light compared with the maps off and on: Costa Alta 153.9 -> 153.3, Sakura circuit 116.3 -> 114.8. Nothing got brighter to look better.

## Brief 3 (five effects), and how the two lists run together
Nothing of it is built yet. Both lists keep their own stops; the owner says when to go on.

| Order | Step | Android's Mobile renderer |
|---|---|---|
| 1 | Brief 2, effects 3-4: flat light and reflections, bloom; stop | second camera on High, probes below; bloom is supported, the picture stops at brightness 2 |
| 2 | Brief 2, effect 5: light beams | faked with cone and shaft meshes |
| 3 | Brief 3, effect 1: spline road tool, on a new test track only; stop | supported (made in the editor, saved as meshes) |
| 4 | Brief 3, effects 2-3: scattering sky, clouds; stop | baked small textures; clouds as layers on the sky dome |
| 5 | Brief 3, effect 4: GPU particles | supported; soft edges near surfaces to be checked on the phone |
| 6 | Motion blur, and the one colour grade both lists ask for; stop | blur as a screen pass; one LUT per map, matched to the new sky |

Colour grading is last in both lists, so it is done once, after the new sky. That moves brief 2's last stop to the end.

### Free 3D tools
- Hunyuan3D-2: not used. Its licence leaves out the EU, the UK and South Korea, and this game is a public download.
- TRELLIS / TRELLIS.2: MIT licence, fits. No graphics card here; only its public demo could make models. Not used yet.
- Blender 5.3 with Poly Haven (CC0): made everything in effects 1 and 2 of brief 2.
