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
@export var plan_origin: Vector2 = Vector2.ZERO  ## where the design drawing's (0, 0) went: world = plan - this
@export var line_margin: float = 2.2  ## m the racing line keeps from the road edge (half a car and a bit)
@export var line_lateral_g: float = 1.6  ## default grip for line_speed(): what an arcade car holds in a bend

func piece(kind: String) -> Dictionary:
	for q in set_pieces:
		if str(q["kind"]) == kind:
			return q
	return {}

func pieces(kind: String) -> Array[Dictionary]:
	return set_pieces.filter(func(q: Dictionary) -> bool: return str(q["kind"]) == kind)
