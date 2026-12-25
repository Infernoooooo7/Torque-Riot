class_name RedlineCivilianRules
extends Resource
## Ordinary traffic on a REDLINE circuit (2.5): what drives there, how it drives and what hitting it does.

@export_group("Street")
@export var amounts: Array[String]  ## settings["traffic"]: names, "none" first
@export var amount_names: Array[String]
@export var per_km: Array[float]  ## cars a kilometre for each of them
@export var most: int  ## cars, whatever the length of the lap
@export var lanes: Array[float]  ## centres, share of the usable half of the road, left to right
@export var lane_speed: Array[float]  ## m/s: everybody in a lane drives alike, so nobody runs into anybody
@export var clear_from: float  ## m after the start line without a car when the lights go out
@export var clear_to: float  ## m before it
@export var ramp_reach: float  ## m before and after a ramp the lanes make room for it
@export var ramp_room: float  ## m from a ramp's edge to the middle of the nearest lane
@export var edge_room: float  ## m from the edge of the road
@export var ease_m: float  ## m a change of lane is spread over
@export_group("Cars")
@export var kinds: Array[String]  ## files in assets/models/redline/traffic
@export var weights: Array[float]
@export var length: Array[float]
@export var width: Array[float]
@export var height: Array[float]
@export var axles: Array[Vector3]  ## z of the front and rear one, radius of a wheel
@export var lamps_head: Array[Vector3]  ## the right-hand one of each kind (2.15, Halo)
@export var lamps_tail: Array[Vector3]
@export var colors: Array[Color]
@export_group("Meeting them")
@export var side_deep: float  ## m of overlap up to which it was only a brush along the side
@export var side_push: float  ## m/s away from it
@export var side_keep: float  ## share of the speed left after a brush
@export var ram_keep: Array[float]  ## share of the closing speed left after running into one, by strength of nitro
@export var wreck_from: float  ## m/s: faster than this without nitro and you are wrecked
@export var knock: float  ## share of the closing speed it takes along
@export var knock_side: float
@export var knock_up: float  ## m/s up per m/s of closing speed
@export var knock_up_max: float
@export var flip_from: Array[float]  ## closing m/s for one turn over, two, three
@export var drag: float  ## 1/s a hit car loses its speed at
@export var lies_s: float  ## s before a hit car is taken away
@export var back_clear: float  ## m around it without a racer before it drives again
