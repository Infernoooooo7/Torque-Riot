# MEDIUM preset per circuit (1.0.7)

Harbor-style race with 8 cars, 10 s benchmark on the container (Xvfb + lavapipe): draw calls and
triangles per frame are real, frame rate is not (measure that on the phone: Settings → Benchmark).
"Before" = 1.0.6 code; only the first five circuits were measured before the changes started (the next
two ran after the turret change and are left out).

| Circuit | Venue | Draws before | Draws after | Triangles after |
|---|---|---|---|---|
| riot_ring | harbor | 250 | 215 | 184k |
| canopy_run | jungle | 230 | 205 | 248k |
| dune_sprint | desert | 225 | 199 | 212k |
| neon_hook | neon | 248 | 223 | 203k |
| frost_run | winter | 254 | 228 | 263k |
| ember_speedway | volcano | — | 201 | 201k |
| petal_esses | sakura | — | 223 | 219k |
| scrap_alley | scrapyard | — | 253 | 235k |
| orbit_ring | galactic | — | 180 | 157k |
| reef_run | underwater | — | 200 | 232k |
| riot_ring_reverse | neon | — | 201 | 158k |
| dune_sprint_reverse | harbor | — | 172 | 127k |

Changes: turret mount one shared mesh (8 → 2 draws per car), harbor skyline one mesh and its aviation
lights three blinking groups (44 → 4), galactic crystal clusters 10 → 4 surfaces, scrapyard crushed-car
stacks 6 → 4. Guarded by tests/integration/test_render_budget.gd (static, unculled estimate).
