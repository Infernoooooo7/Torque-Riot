# Milestone plan

One milestone per session. Each ends with: milestone tests green, features.json evidence, a
claude-progress.md entry, a fresh-context reviewer pass (correctness + acceptance gaps only),
commit "M<n>: <summary>", push. A detailed task plan for each milestone is written at the start
of its session in `docs/superpowers/plans/` (M0's exists now).

| M | Goal | Features | Model / effort (owner's setting) | Owner involvement |
|---|---|---|---|---|
| M0 | Scaffold, test runner, asset pipeline, license check, Android APK export | M0-01..09 | Sonnet/Opus | approve dl.google.com host; install APK (M0-09) |
| M1 | Drivable kart, drift/boost, chase cam, touch + keyboard input, greybox arena | M1-01..17 | Sonnet | drive on phone (M1-17) |
| M2 | LAN multiplayer, discovery, Join by IP, snapshots, interpolation, `--server` | M2-01..19 | **Opus high** | phone + laptop LAN (M2-18/19) |
| M3 | Crates, 6 weapons, hull, respawn, Scrap Brawl, bots, juice, results | M3-01..18 | Sonnet | combat feel (M3-18) |
| M4 | Wreck Echo, Bounty Crown, Surface Shots, Harbor Shifts, 4 weapons, Crew Brawl, Beacon Hold, lobby config | M4-01..13 | **Opus high** | — |
| M5 | In-house kart/crane models, harbor arena, PBR, lighting, wet shader, VFX, audio, presets, benchmark | M5-01..14 | Sonnet | look + FPS on phone (M5-11/12) |
| M6 | Menus, settings, accessibility, garage, credits, better bots, release APK, docs | M6-01..12 (+S1-S4 optional) | Sonnet | menus on phone (M6-11) |

Dependencies: M1 needs M0's runner and export; M2 needs M1's InputFrame and kart; M3 needs M2's
event RPCs; M4 needs M3's weapon/zone base; M5 can start art docs any time but builds on M4's arena
hooks (Harbor Shift effects); M6 last.

Risks tracked: sphere-kart seam bumps under Jolt (M1 seam test decides); broadcast filtered on
some phones (Join by IP always visible); Mobile-renderer effect gaps (M5 audit); lightmap baking
headless (fallback: one-time editor steps for the owner).
