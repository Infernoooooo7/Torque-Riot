class_name CarRoster
extends Resource
## The cars a player can pick in the Garage (0.8, owner request). Looks only: every car drives on
## the same kart ball, so hitbox and handling are identical. Models are our own designs
## (tools/models/build_cars.gd), fictional names, no badges. Indices travel in the LAN look.

@export var ids: Array[String] = []
@export var names: Array[String] = []
@export var taglines: Array[String] = []
@export var models: Array[String] = []  ## res:// .glb paths
@export var headlights: Array[Vector3] = []  ## spot light position on each body
@export var hoods: Array[Vector3] = []  ## hood decal position
@export var hood_tilts: Array[float] = []  ## hood decal tilt (deg)
@export var lets_go: Array[bool] = []  ## meme car: "Let's go!" on respawn and on every smash
@export var engines: Array[String] = []  ## 1.0.12: data/engines/<id>.tres, the car's engine voice
@export var exhausts: Array[Vector3] = []  ## 1.0.18: exhaust tip (right-hand one of a pair), car-local
@export var exhaust_pairs: Array[bool] = []  ## a mirrored tip on the left too
@export var lamps_head: Array[Vector3] = []  ## 2.15: right-hand head lamp of a body built for RIOT (x = 0: one in the middle)
@export var lamps_tail: Array[Vector3] = []  ## tools/models/bake_far.gd measures both
@export var specs: Array[String] = []  ## 2.1: the REDLINE car this is (data/redline/cars), "" = built for RIOT
@export var turrets: Array[Vector3] = []  ## 2.1: where the gun stands on a REDLINE car
@export var spec_scale: float = 0.58  ## REDLINE cars are full size; RIOT's yard is built for smaller ones

## The cars modelled for RIOT itself (plates, separate wheels), without REDLINE's.
func built_for_riot() -> Array[int]:
	var out: Array[int] = []
	for i in count():
		if spec(i).is_empty():
			out.append(i)
	return out

## The REDLINE car behind entry `i`, or "".
func spec(i: int) -> String:
	return specs[i] if i < specs.size() else ""

## Both lamps of a pair from the measured right-hand one.
func lamps_of(right: Array[Vector3], i: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if i < right.size() and right[i] != Vector3.ZERO:
		out.append(right[i])
		if right[i].x > 0.0:
			out.append(right[i] * Vector3(-1, 1, 1))
	return out

func count() -> int:
	return ids.size()

func index_of(id: String) -> int:
	return ids.find(id)
