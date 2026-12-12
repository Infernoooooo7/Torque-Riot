# Progress log

## 2026-12-12 — Planning session (pre-M0)
- Done: read brief; downloaded Godot 4.7.2 + export templates (Linux/Windows x86_64 only; Android
  templates still needed) into tools/godot and ~/.local/share/godot/export_templates/4.7.2.stable;
  allowed asset hosts (api.polyhaven.com, dl.polyhaven.org, ambientcg.com, kenney.nl) on the env;
  verified Xvfb + lavapipe renders Forward+; owner Q&A (Android only, OnePlus 15R, stick+buttons, in-house models,
  2-plate hull, 1 laptop); wrote SPEC.md, features.json (106 entries), CLAUDE.md, DECISIONS.md,
  MANUAL_TESTS.md, design doc, milestone plan.
- Broken / open: Android SDK host (dl.google.com) not yet allowed; Android export templates not extracted.
- Next: wait for owner "go", then M0 (see docs/plans/milestones.md).
- Resume: `cd /home/user/Torque-Riot && cat claude-progress.md && git log -10 --oneline`

## 2026-12-12 — M0 Scaffold & harness (done, 2 items need owner)
- Done: project.godot (Mobile renderer, Jolt, 60 Hz pinned, ETC2/ASTC, sensor-landscape=4); scripts/init.sh
  (idempotent Godot + templates incl. Android); headless runner (tests/run_tests.tscn, --fixed-fps 60, Logger-based
  error capture, per-test timeout, 7 self-test fixtures); GDScript license check + CREDITS generation; Python
  fetcher (Poly Haven HDRI/textures + ambientCG, md5, .part files, atomic ledger); Android export via Ubuntu
  JDK17/apksigner/zipalign (no dl.google.com needed: scripts/setup_android.sh); boot screen; debug APK (37 MB).
- Review: fresh reviewer found 8 issues (orientation 6→4, runner error leaks, license-check holes, fetch
  robustness); all fixed with tests.
- Open: M0-05 passes:false — ambientCG zips come from acg-download.struffelproductions.com (blocked); materials
  came from Poly Haven instead. Owner: allow that host or accept Poly Haven. M0-09 needs_manual_check (APK sent).
- Next: M1 (plan: docs/superpowers/plans/2026-12-12-m1-drivable-kart.md). Draft M1 code is in
  /tmp/claude-0/s/828008043648/scratchpad/m1 (may be gone after restart; plan describes everything).
- Resume: scripts/init.sh && scripts/setup_android.sh && scripts/run_tests.sh
