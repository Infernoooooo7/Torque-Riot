class_name RedlineNetTuning
extends Resource
## How a client shows REDLINE cars (RedlineNetView). Values live in data/redline/net.tres.

@export var enabled: bool = true  ## off = the kart modes' interpolation 50-100 ms in the past
@export var predict_own: bool = true  ## the player's own car answers the stick at once
@export_group("Clock")
@export var lead_min: float  ## ticks shown past the newest snapshot
@export var lead_max: float  ## ticks: never guess further ahead than this
@export var clock_gain: float  ## share of the clock's error taken out per snapshot
@export var clock_snap: float  ## ticks of error that jump instead
@export_group("Other cars")
@export var rate_smooth: float  ## share of a new turn rate / acceleration taken per snapshot
@export var turn_max: float  ## rad/s
@export var accel_max: float  ## m/s²
@export var blend_time: float  ## s a wrong guess is eased out over
@export var jump: float  ## m of error shown at once (a respawn)
@export_group("Own car")
@export var gain_side: float  ## share of the sideways error taken out per snapshot
@export var gain_along: float  ## ...along the road (mostly timing noise)
@export var gain_turn: float  ## ...of the heading
@export var gain_speed: float  ## ...of the velocity
@export var gain_tank: float
@export var snap: float  ## m of error that sets the car where the host has it
@export var snap_turn: float  ## rad
@export var disagree: int  ## snapshots a different drift or nitro state is tolerated
