class_name DrumRules
extends Resource
## Fuel drums (2.8): where they stand and how they go off. Used from data/drums.tres.

@export var count: int = 6  ## groups in the yard
@export var gap: float = 1.15  ## m between a cover box and the middle of its drums
@export var clear_of: float = 3.4  ## m to crates, spawns, ramps and the bots' way round
@export var apart: float = 7.0  ## m between two groups at least
@export var body_radius: float = 0.72  ## m, the group as something to drive into
@export var body_height: float = 1.7  ## m: tall enough for a shot from any car's roof
@export var shot_reach: float = 1.15  ## m a bullet may land from the middle
@export var blast_radius: float = 5.0  ## m: a plate from everyone in here with a clear line
@export var ram_speed: float = 9.0  ## m/s: driven into faster than this, they go off
@export var ram_reach: float = 1.55  ## m, car to drums: touching, with a tick of travel; brushing past is fine
@export var chain_delay: float = 0.22  ## s until the next group in the blast goes off
@export var back_after: float = 24.0  ## s until new drums stand there
@export var back_clear: float = 5.0  ## m: not while a car is this close
