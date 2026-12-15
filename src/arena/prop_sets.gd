class_name PropSets
extends Resource
## Scanned-prop sets per map (realism stage 1, 0.14.0). sets: theme id (or "_race" for every circuit)
## -> [{slug, count, off_min, off_max, scale_min, scale_max, stack, align, shadow}, ...]
## off_* are metres beyond the barrier line (circuits) or the yard wall (brawl). shadow stays false: scenery
## outside the play area casts no shadow (mobile rule, test_adaptive_resolution).

@export var sets: Dictionary = {}
