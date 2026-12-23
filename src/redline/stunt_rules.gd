class_name RedlineStuntRules
extends Resource
## Tricks in the air and the ramps they start from (data/redline/stunts.tres).

@export_group("Tricks")
@export var min_left: float  ## s of flight still to come that a trick needs
@export var from_air: float  ## s off the ground before one starts
@export var roll_s: float  ## s one barrel roll takes at least
@export var spin_s: float  ## s one flat spin takes at least
@export var max_turns: int
@export var roll_steer: float  ## stick this far over in the air = barrel roll
@export var done_early: float  ## s before the wheels touch that the turn is complete
@export var counts_from: float  ## share of the turn that still counts as landed
@export var pay: float  ## share of the tank per full turn
@export var whirl_pay: float  ## for a spin on the road
@export_group("Ramps")
@export var width: float  ## m of the flat top
@export var length: float  ## m
@export var height: float  ## m at the lip
@export var curve: float  ## height grows with distance to this power: it starts flush with the road
@export var twist_deg: float  ## lean of a twisted ramp at its lip
@export var flank_deg: float  ## slope of the sides (less than a wall's)
@export_group("Where they stand")
@export var per_lap: int
@export var apart: float  ## m between two of them
@export var per_lap_all: int  ## with the ones only Stunt Run has
@export var apart_all: float
@export var from_start: float  ## m after the line, and before it, kept free
@export var run_up: float  ## m before the ramp that is straight enough
@export var run_up_deg: float  ## most the road turns over it
@export var line_gap: float  ## m between the fast line and the ramp's flat top
@export var land_room: float  ## m from the road's edge a flight must come down
@export var land_deg: float  ## most the road may have turned by then
@export var try_speeds: Array[float] = []  ## m/s
@export var headroom: float  ## m of free air over the flight
