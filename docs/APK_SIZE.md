# APK size

Budget (data/apk_budget.tres, checked by tests/unit/test_apk_budget.gd without exporting):
the limits are in that file. The owner lifted the old 200 MB ceiling on 2026-12-25 ("goes upto gigabytes"); see 2.17.0 below.
Measure: `scripts/export.sh android-release`, then `unzip -lv builds/android/torque_riot-release.apk | sort -k3 -n -r | head -40`.
Imported files live under `assets/.godot/imported/<source name>-<hash>.<format>.ctex` in the APK; the
matching `.import` file next to the source names it. Godot 4.7 stores the assets uncompressed in the APK
(so they can be memory-mapped): the APK grows by exactly the imported size.

## 2026-12-25 (2.17.0): larger on purpose

| What | Before | Now |
|---|---|---|
| Ground, rock and wall pictures | 1K | 2K; 4K for the large rocks' and grounds' colour |
| Scanned props | 1K, some 512 | 2K |
| Packed AO/roughness maps | 512 | 1K |
| Skies you look at | 2K | 8K beside the 2K one, which still makes the reflections (33.5 MB each) |

Release APK: 198.1 MB -> 746.6 MB; imported assets 712.7 MB.
What it costs a phone: video memory, not frame time (compressed pictures with mipmaps; a sky is read once a pixel).

## 2026-12-16: 220.3 MB -> 155.8 MB (-64.5 MB, -29 %)

| Change | Saved |
|---|---|
| 7 sky panoramas (2048x1024 HDR): RGBE9995 uncompressed (8.4 MB each) -> VRAM compressed with HDR compression = ASTC 4x4 HDR on the phone (2.1 MB each), full 2K width kept, no mipmaps (as before) | 44.0 MB |
| AO/roughness/metal (`_arm_`, `_rough_`) maps of the 21 scanned props imported at 512 px instead of 1K (guns and the ammo box keep 1K: they sit on the car next to the camera) | 13.1 MB |
| Terrain roughness maps of the 14 themed venues at 512 px (harbor asphalt and rusty_metal_02, which the car paint detail and the wet harbor floor read up close, keep 1K) | 7.3 MB |
| `screenshots/*`, `benchmarks/*` added to both Android presets' exclude filters (they already had .gdignore, so 0 MB today; keeps them out if the .gdignore goes) | 0 |

Checked and left alone:
- Nothing unused is exported: every model texture is reached from a baked `_prop.res`, every terrain set
  from a map/theme, `tests/ tools/ docs/` were already excluded, the scans' `_2k.gltf`/`.bin` too, and the
  harbor's two AO maps are still used (test_apk_textures).
- No audio files: all game sound is synthesised in code.
- No duplicate formats: the Android export ships only the `.etc2.ctex` (or `.astc.ctex`) variant; the
  `.s3tc/.bptc` imports are desktop-only. ETC2 stays the format for LDR textures: Godot's ASTC import is
  4x4 (8 bpp) while ETC2 RGB is 4 bpp, so switching would double colour maps for no visible gain.
  Normal maps are EAC RG11 (8 bpp) either way.
- Normal and albedo maps keep their size (surface detail of the scans; visible up close).
- The engine library (24 MB deflated) is the export template's.

Skies on phones without ASTC HDR: Godot decodes the ASTC HDR texture to RGBA half at load
("Image format ASTC_4x4_HDR not supported by hardware, converting to RGBAHalf", verified under lavapipe):
it still renders the same, using 16 MB of video memory for the one sky in use instead of 8 MB before.
Every Vulkan-class Android GPU supports ASTC LDR, which is what selects the `.astc.ctex` file.

Quality: the ASTC HDR skies differ from the source by 0.02-0.05 stops on average (goegap: 0.7/255 mean
after tonemapping; rendered sky A/B identical to the eye). Desert circuit A/B at 1280x720
(screenshots/apk_size_before.png / apk_size_after.png): mean pixel difference 0.08/255, no visible change.

## Top 30 entries

### Before (1.0.32): 220.3 MB

| # | MB in APK | Source | Stored as |
|---|---|---|---|
| 1 | 24.02 | `lib/arm64-v8a/libgodot_android.so` | native lib (deflated) |
| 2 | 8.39 | `assets/hdri/chinese_garden_2k.hdr` | RGBE9995 uncompressed |
| 3 | 8.39 | `assets/hdri/frozen_lake_2k.hdr` | RGBE9995 uncompressed |
| 4 | 8.39 | `assets/hdri/goegap_2k.hdr` | RGBE9995 uncompressed |
| 5 | 8.39 | `assets/hdri/industrial_sunset_puresky_2k.hdr` | RGBE9995 uncompressed |
| 6 | 8.39 | `assets/hdri/modern_buildings_night_2k.hdr` | RGBE9995 uncompressed |
| 7 | 8.39 | `assets/hdri/moonlit_golf_2k.hdr` | RGBE9995 uncompressed |
| 8 | 8.39 | `assets/hdri/rainforest_trail_2k.hdr` | RGBE9995 uncompressed |
| 9 | 1.79 | `classes.dex` | APK |
| 10 | 1.40 | `assets/models/ammo_box/textures/ammo_box_nor_gl_2k.jpg` | ETC2/EAC |
| 11 | 1.40 | `assets/models/barrel_03/textures/barrel_03_nor_gl_2k.jpg` | ETC2/EAC |
| 12 | 1.40 | `assets/models/bolt_action_rifle_7_62/textures/bolt_action_rifle_7_62_accesories_nor_gl_2k.jpg` | ETC2/EAC |
| 13 | 1.40 | `assets/models/bolt_action_rifle_7_62/textures/bolt_action_rifle_7_62_nor_gl_2k.jpg` | ETC2/EAC |
| 14 | 1.40 | `assets/models/concrete_road_barrier_02/textures/concrete_road_barrier_02_nor_gl_2k.jpg` | ETC2/EAC |
| 15 | 1.40 | `assets/models/covered_car/textures/covered_car_nor_gl_2k.jpg` | ETC2/EAC |
| 16 | 1.40 | `assets/models/dead_tree_trunk/textures/dead_tree_trunk_nor_gl_2k.jpg` | ETC2/EAC |
| 17 | 1.40 | `assets/models/industrial_pastic_container/textures/industrial_pastic_container_nor_gl_2k.jpg` | ETC2/EAC |
| 18 | 1.40 | `assets/models/modular_street_seating/textures/modular_street_seating_armrests_nor_gl_2k.jpg` | ETC2/EAC |
| 19 | 1.40 | `assets/models/modular_street_seating/textures/modular_street_seating_connectors_nor_gl_2k.jpg` | ETC2/EAC |
| 20 | 1.40 | `assets/models/modular_street_seating/textures/modular_street_seating_supports_nor_gl_2k.jpg` | ETC2/EAC |
| 21 | 1.40 | `assets/models/modular_street_seating/textures/modular_street_seating_timber_nor_gl_2k.jpg` | ETC2/EAC |
| 22 | 1.40 | `assets/models/moon_rock_01/textures/moon_rock_01_nor_gl_2k.jpg` | ETC2/EAC |
| 23 | 1.40 | `assets/models/moon_rock_03/textures/moon_rock_03_nor_gl_2k.jpg` | ETC2/EAC |
| 24 | 1.40 | `assets/models/namaqualand_rocks_01/textures/namaqualand_rocks_01_nor_gl_2k.jpg` | ETC2/EAC |
| 25 | 1.40 | `assets/models/old_military_crate/textures/old_military_crate_nor_gl_2k.jpg` | ETC2/EAC |
| 26 | 1.40 | `assets/models/old_tyre/textures/old_tyre_nor_gl_2k.jpg` | ETC2/EAC |
| 27 | 1.40 | `assets/models/painted_wooden_bench/textures/painted_wooden_bench_nor_gl_2k.jpg` | ETC2/EAC |
| 28 | 1.40 | `assets/models/plastic_crate_01/textures/plastic_crate_01_nor_gl_2k.jpg` | ETC2/EAC |
| 29 | 1.40 | `assets/models/quiver_tree_01/textures/quiver_tree_01_leaf_nor_gl_2k.jpg` | ETC2/EAC |
| 30 | 1.40 | `assets/models/quiver_tree_01/textures/quiver_tree_01_trunk_nor_gl_2k.jpg` | ETC2/EAC |

| Group | MB |
|---|---|
| scanned-model textures | 81.1 |
| sky panoramas (assets/hdri) | 58.7 |
| terrain/car textures | 47.3 |
| engine (libgodot_android.so) | 24.5 |
| everything else (scripts, meshes, fonts, dex, ...) | 8.5 |

### After: 155.8 MB

| # | MB in APK | Source | Stored as |
|---|---|---|---|
| 1 | 24.02 | `lib/arm64-v8a/libgodot_android.so` | native lib (deflated) |
| 2 | 2.10 | `assets/hdri/chinese_garden_2k.hdr` | ASTC 4x4 HDR |
| 3 | 2.10 | `assets/hdri/frozen_lake_2k.hdr` | ASTC 4x4 HDR |
| 4 | 2.10 | `assets/hdri/goegap_2k.hdr` | ASTC 4x4 HDR |
| 5 | 2.10 | `assets/hdri/industrial_sunset_puresky_2k.hdr` | ASTC 4x4 HDR |
| 6 | 2.10 | `assets/hdri/modern_buildings_night_2k.hdr` | ASTC 4x4 HDR |
| 7 | 2.10 | `assets/hdri/moonlit_golf_2k.hdr` | ASTC 4x4 HDR |
| 8 | 2.10 | `assets/hdri/rainforest_trail_2k.hdr` | ASTC 4x4 HDR |
| 9 | 1.79 | `classes.dex` | APK |
| 10 | 1.40 | `assets/models/ammo_box/textures/ammo_box_nor_gl_2k.jpg` | ETC2/EAC |
| 11 | 1.40 | `assets/models/barrel_03/textures/barrel_03_nor_gl_2k.jpg` | ETC2/EAC |
| 12 | 1.40 | `assets/models/bolt_action_rifle_7_62/textures/bolt_action_rifle_7_62_accesories_nor_gl_2k.jpg` | ETC2/EAC |
| 13 | 1.40 | `assets/models/bolt_action_rifle_7_62/textures/bolt_action_rifle_7_62_nor_gl_2k.jpg` | ETC2/EAC |
| 14 | 1.40 | `assets/models/concrete_road_barrier_02/textures/concrete_road_barrier_02_nor_gl_2k.jpg` | ETC2/EAC |
| 15 | 1.40 | `assets/models/covered_car/textures/covered_car_nor_gl_2k.jpg` | ETC2/EAC |
| 16 | 1.40 | `assets/models/dead_tree_trunk/textures/dead_tree_trunk_nor_gl_2k.jpg` | ETC2/EAC |
| 17 | 1.40 | `assets/models/industrial_pastic_container/textures/industrial_pastic_container_nor_gl_2k.jpg` | ETC2/EAC |
| 18 | 1.40 | `assets/models/modular_street_seating/textures/modular_street_seating_armrests_nor_gl_2k.jpg` | ETC2/EAC |
| 19 | 1.40 | `assets/models/modular_street_seating/textures/modular_street_seating_connectors_nor_gl_2k.jpg` | ETC2/EAC |
| 20 | 1.40 | `assets/models/modular_street_seating/textures/modular_street_seating_supports_nor_gl_2k.jpg` | ETC2/EAC |
| 21 | 1.40 | `assets/models/modular_street_seating/textures/modular_street_seating_timber_nor_gl_2k.jpg` | ETC2/EAC |
| 22 | 1.40 | `assets/models/moon_rock_01/textures/moon_rock_01_nor_gl_2k.jpg` | ETC2/EAC |
| 23 | 1.40 | `assets/models/moon_rock_03/textures/moon_rock_03_nor_gl_2k.jpg` | ETC2/EAC |
| 24 | 1.40 | `assets/models/namaqualand_rocks_01/textures/namaqualand_rocks_01_nor_gl_2k.jpg` | ETC2/EAC |
| 25 | 1.40 | `assets/models/old_military_crate/textures/old_military_crate_nor_gl_2k.jpg` | ETC2/EAC |
| 26 | 1.40 | `assets/models/old_tyre/textures/old_tyre_nor_gl_2k.jpg` | ETC2/EAC |
| 27 | 1.40 | `assets/models/painted_wooden_bench/textures/painted_wooden_bench_nor_gl_2k.jpg` | ETC2/EAC |
| 28 | 1.40 | `assets/models/plastic_crate_01/textures/plastic_crate_01_nor_gl_2k.jpg` | ETC2/EAC |
| 29 | 1.40 | `assets/models/quiver_tree_01/textures/quiver_tree_01_leaf_nor_gl_2k.jpg` | ETC2/EAC |
| 30 | 1.40 | `assets/models/quiver_tree_01/textures/quiver_tree_01_trunk_nor_gl_2k.jpg` | ETC2/EAC |

| Group | MB |
|---|---|
| scanned-model textures | 68.0 |
| terrain/car textures | 39.9 |
| engine (libgodot_android.so) | 24.5 |
| sky panoramas (assets/hdri) | 14.7 |
| everything else (scripts, meshes, fonts, dex, ...) | 8.5 |

