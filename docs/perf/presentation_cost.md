# Per-frame cost of the 1.0.12–1.0.19 presentation (2026-12-16)

Measured in the test runner (headless, desktop CPU) by calling each per-frame function 300 times in
an 8-car race on Riot Ring with every presentation layer on. A phone runs GDScript roughly 3–4x
slower, so multiply by about 3–4 for the OnePlus 15R.

| Function | Cars | ms per frame |
|---|---|---|
| EngineSound._process | 8 | 0.052 |
| TyreSound._process (before 1.0.20) | 8 | 0.155 |
| CrowdSound._process | 1 stand | 0.018 |
| KartVisual._update_lights | 8 | 0.010 |
| RaceTiming.update | 8 | 0.080 |
| Juice crash detection | 8 | 0.007 |
| RacePanel.tower_lines | — | 0.009 |
| **Total** | | **~0.36** |

1.0.20 changes:
- Other cars' tyres read the road surface every 4th frame (they only squeal audibly).
- Silent loops are paused instead of mixed at -80 dB: in an 8-car race at speed, 13 of the 33
  engine / tyre / crowd loops run (test_audio_budget keeps it at 20 or fewer).
