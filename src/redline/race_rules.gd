class_name RedlineRaceRules
extends Resource
## REDLINE's own race rules, on top of ModeDef's race values (data/modes/redline.tres). Values live in
## data/redline/race_rules.tres.

@export_group("Start")
@export var launch_speed: float  ## m/s everybody on the gas rolls away with at GO
@export var launch_clear: float  ## m of free road a rival needs in front for it
@export var perfect_nitro: float  ## tank a perfect start is worth
@export_group("Back on the road")
@export var reset_speed: float  ## m/s
@export var reset_back: float  ## m further back than where it went wrong
@export var reset_lane: float  ## m between the places cars are set down at
@export var reset_clear: float  ## m along the road kept free of other cars, if a lane allows
@export var ghost_s: float  ## s nobody can touch a car that was just set back
@export var ghost_clear: float  ## m to the next car before it is solid again
@export var ghost_max_s: float  ## s, whatever happens
@export var below: float  ## m under the road = fell out of the world
@export var outside: float  ## m past the barrier
@export var stuck_speed: float  ## m/s
@export var stuck_s: float  ## s on the pedals without moving
@export var over_up: float  ## the roof points further down than this (up.y)...
@export var over_s: float  ## ...for this long
@export var air_max_s: float  ## s
@export var hold_s: float  ## s the reset button is held
@export var again_s: float  ## s between two manual resets
@export_group("Wrecks")
@export var wreck_closing: Array[float] = []  ## m/s into another car that wrecks it, by strength of nitro
@export var whirl_wrecks: bool  ## spinning on the road throws whoever is touched
@export var wreck_s: float  ## s before a wrecked car is set back on the road
@export var wreck_nitro: float  ## tank the wrecker gets
@export_group("Wrong way")
@export var wrong_speed: float  ## m/s backwards along the track
@export var wrong_s: float  ## s before it is called
@export var wrong_bot_s: float  ## s after which a rival is set back
@export_group("Finish")
@export var humans_done_grace: float  ## s left once every player is home
@export_group("Results")
@export var hard_wall: float  ## m/s into a wall that costs the clean race
@export var air_min: float  ## s in the air that counts
