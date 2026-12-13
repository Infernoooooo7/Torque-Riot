# M4 — Signature Mechanics + Modes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Wreck Echo, Bounty Crown, Surface Shots, Harbor Shifts, the last four weapons, Crew Brawl,
Beacon Hold, full lobby config (incl. lives), every mode verified over the LAN harness, and a documented
prediction decision.

**Architecture:** Same event-sourced pattern as M3. New host systems: `SurfaceZones` (oil/tar/boost
strips, 8 s, applied to karts as grip/speed multipliers), `HarborShifts` (45 s cycle, 5 s warning,
apply/revert), mode subclasses override `BaseMode` hooks (`allows_damage`, `points_for_smash`,
`host_on_smash`, `host_tick`, `standings`). Smashed karts become **ghosts** (Wreck Echo) instead of
vanishing: no collisions, no weapons, driven by their owner's input until respawn.

**Spec:** SPEC.md §4–§6, §10; features M4-01..M4-13.

## Global Constraints
- Numbers in data: `data/weapons/{slick_can,tar_lobber,magnet_pulse,tick_charge}.tres`, `data/modes/*.tres`,
  `data/shifts.tres` (`ShiftDef`: interval 45 s, warning 5 s, per-shift durations/effects), surface values in
  `ModeDef` (zone life 8 s, oil grip ×, tar speed ×, strip boost tier).
- Telegraphs for Magnet Pulse and Tick Charge (orange rings/pulses), as for Mortar.
- Crew Brawl: friendly fire off; Okabe–Ito colorblind-safe team colours.
- Beacon Hold: personal 60 s countdowns, holder 15% slower and marked, any hit drops it.

## Review Focus
1. Ghost steal must not fire twice for the same death or when the killer is also a ghost.
2. Crown with ties → nobody; crown holder disconnecting → crown recomputed.
3. Zones/Shifts must fully revert (grip/speed multipliers back to 1, lights back on) even if a match ends mid-shift.
4. Tick Charge must pass on ramming exactly once per contact and never smash a ghost.
5. Lives = 0 means unlimited; with lives, the last kart/team standing ends the round early.

## Tasks
1. Surface zones + Slick Can + Tar Lobber + Overdrive rear strip + pads as zones (M4-01/02/07).
2. Magnet Pulse + Tick Charge (M4-03/04).
3. Wreck Echo ghosts (M4-05). 4. Bounty Crown + Crown Breaker award (M4-06).
5. Harbor Shifts (M4-08) incl. visuals (fog, rain, blackout, crane drop) and lobby toggles.
6. Crew Brawl (M4-09), Beacon Hold (M4-10), lives + lobby config sync (M4-11), lobby UI.
7. LAN `modes` scenario (M4-12). 8. Prediction decision (M4-13). 9. APK, evidence, review, commit.
