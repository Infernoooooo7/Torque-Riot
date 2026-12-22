class_name RedlineTrackDef
extends TrackDef
## A REDLINE circuit: a wide, fast road through real terrain. `points3` replaces TrackDef.points:
## x, y (height), z in metres. Widths/banks are per control point (empty = road_width / flat).

@export var points3: PackedVector3Array = []
@export var widths: PackedFloat32Array = []  ## m, kerb to kerb
@export var banks: PackedFloat32Array = []  ## deg; + = the right-hand side is lower
@export var environment: StringName = &"neon_city"  ## which world is built round it (RedlineTrack)
@export var set_pieces: Array[Dictionary] = []  ## {"kind", "at" (m), ...}: tunnels, jumps, bridges
@export var blurb: String = ""
@export var order: int = 0
