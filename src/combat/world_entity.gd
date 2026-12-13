class_name WorldEntity
extends RefCounted
## Placed things: proximity mines, decoy flares, bait crates. Host triggers; all peers render.

enum Kind { MINE, DECOY, BAIT, OIL, TAR, STRIP, MAGNET, TICK_TRAP }

## Surface Shots: areas that change handling while a kart is inside (SPEC §5.4).
static func is_zone(kind: int) -> bool:
	return kind == Kind.OIL or kind == Kind.TAR or kind == Kind.STRIP

var id: int
var kind: int = Kind.MINE
var owner: int = -1
var pos: Vector3
var radius: float = 2.0
var armed_tick: int = 0
var expire_tick: int = 0
var node: Node3D
