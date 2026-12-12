# Torque Riot — design (2026-12-12)

The full technical reference is `SPEC.md`; this note records intent and the choices made in planning.

## Intent
An original, instantly learnable kart-battle brawler the owner can play with friends on Android
phones over local Wi-Fi/hotspot: 3-minute rounds, big readable hits, constant comebacks, and a
realistic rainy night-harbor look that still runs at 60 fps on a flagship phone.

## Goals / non-goals / anti-goals
- Goals: touch-first play on Android; 2–8 player LAN; every mechanic tested headless via input.
- Non-goals: internet play, iOS/desktop release builds, monetization, rollback netcode.
- Anti-goals: anything copied from an existing game; effects hiding hazards; tests that pass
  when input is ignored; unledgered assets.

## Constraints
- Godot 4.7.2, GDScript only, Jolt, 60 Hz host simulation, ENet host-authoritative listen server.
- Development happens in a cloud container without a GPU or phone: rendering is checked with
  software Vulkan screenshots; feel, phone FPS and real LAN are owner-run manual tests.
- Owner has 1 laptop (Windows, RTX 4050) + 1 Android flagship.

## Approaches considered
1. **Android-first, Mobile renderer everywhere, presets scale per phone tier (chosen by owner).**
   One code path, honest performance target, desktop-only effects replaced by baked/faked versions.
2. Android + PC with per-platform renderer (Forward+ on PC). More visual ceiling, two render paths
   to tune and test; owner chose Android only.
3. Keep the brief's desktop target, port to mobile later. Rejected: the owner's main target is mobile,
   and a late port would redo UI, controls and graphics.

## Decided by the owner
Android only; flagship phone as baseline; 2-plate hull default with Glass Hull option; left stick +
Fire/Drift/Rear toggle touch layout; graphics scale per device; bots + placeholder models fill lobbies; hero models (karts, cranes, containers) built in-house; test phone OnePlus 15R.

## Left to the builder (recorded in DECISIONS.md as made)
Kart controller (sphere vs raycast, decided by the seam test), prediction (decided in M3/M4 by feel),
exact Mobile-renderer effect replacements (audited at M5), art details within ART_DIRECTION.md.
