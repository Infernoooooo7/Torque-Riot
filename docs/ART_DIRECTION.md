# Torque Riot — Art Direction

## One line
A working container port at 2 a.m. in the rain: wet black asphalt mirroring sodium-orange floodlights,
cold cyan moonlight on steel, and scrap-built karts whose headlights cut through drifting mist.

## Mood references (in words)
- Rain-soaked industrial night photography: sodium vapour orange pooling on wet ground, everything
  else falling off into blue-black.
- Harbour cranes as dark lattices against a hazy sky with blinking red aviation lights.
- Garage-built racing machines: mismatched welded plates, bolts, exposed engines, taped headlights.

## Palette
| Role | Colour | Use |
|---|---|---|
| Sodium light | #FF8A1F → #FFB347 | floodlights, warm rim light, danger telegraphs |
| Moonlight | #9EC7FF (low energy) | key from above, cool shadows |
| Night base | #0E1118 / #1A1F2B | sky, fog, UI backgrounds |
| Neon accent | #FF2E88 (magenta) | team/neon signage, decoy flare |
| Boost | #2EE6FF (cyan) | boost strips/pads, Beacon |
| Pickup | #3DDC6A (green) | Scrap Crates only |
| Rust/steel | #6B3F25 / #5C6470 | containers, kart plates |

**Colour = meaning (never break this):** orange = danger (telegraphs, mines, Tick Charge, crush zones),
cyan = boost/beacon, green = pickup, magenta = team/neon dressing. Nothing decorative may use pure
orange near the ground plane where it could read as a telegraph.

## Materials
- Everything PBR (albedo/normal/roughness/AO); nothing flat-shaded except deliberate unshaded
  telegraph rings and UI.
- Asphalt: custom wet shader — wetness darkens albedo and drops roughness; puddle mask from a noise
  texture; animated ripple normals inside puddles; wetness rises during Rain Squall.
- Containers: painted corrugated steel with rust (Poly Haven rusty_metal_02), 4–6 paint variants.
- Karts: dull painted steel plates over darker frame; emissive headlights (warm white) and taillights
  (red); team colour on body panels only.

## Lighting rules
- Key: moon DirectionalLight (cool, low). Practical light: sodium floodlight towers (warm, strong)
  — they define readable pools where fights happen.
- Mobile renderer: no SSR/SSAO/volumetrics (see DECISIONS audit). Fake them: reflection probes,
  baked AO maps, additive light cones under each floodlight, height fog.
- Blackout shift: floodlights off; only headlights, taillights, muzzle flashes, explosions remain —
  the most dramatic scene in the game; headlight shadows on HIGH+.
- Budget per preset (MEDIUM): 1 shadowed directional, ≤ 8 omni/spot unshadowed, own-kart headlight.

## VFX language
- Explosions: short orange fireball + grey smoke + debris + ground ring, ≤ 0.6 s; never hide
  telegraph rings for more than a few frames.
- Sparks: hot yellow-orange streaks, 0.3–0.5 s.
- Drift charge: tier 1 cyan, tier 2 magenta, tier 3 white-hot sparks from the rear wheels.
- Boost: cyan exhaust flame + speed lines (HIGH+).
- Rain: thin streak particles, splash pops on the ground (HIGH+), camera rain streaks (ULTRA default).

## Camera & composition
- Chase cam ~5.5 m behind/2.2 m above; FOV 70° kicking to 84° at top speed.
- Arena silhouette: low containers inside, tall cranes and floodlight towers at the edge, skyline
  with blinking red lights beyond the water.
