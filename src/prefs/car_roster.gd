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

func count() -> int:
	return ids.size()

func index_of(id: String) -> int:
	return ids.find(id)
