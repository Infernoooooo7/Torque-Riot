class_name ShiftDef
extends Resource
## Harbor Shifts timing and effects (SPEC §5.5). Values in data/shifts.tres.

@export var interval: float = 45.0  ## s between shifts
@export var warning: float = 5.0  ## s of announcement before a shift starts
@export var fog_duration: float = 20.0
@export var fog_density_mult: float = 8.0
@export var rain_duration: float = 25.0
@export var rain_wetness: float = 1.0  ## 0..1 for the wet-asphalt shader (M5)
@export var race_fog_mult: float = 4.0  ## a whole race in fog (1.0.6): thinner than a fog-bank shift
@export var blackout_duration: float = 12.0
@export var crane_drops: int = 3
@export var crane_telegraph: float = 3.0  ## s rings show before containers land
@export var crane_radius: float = 4.0  ## m crush zone
@export var crane_duration: float = 4.0  ## s the shift lasts (telegraph + impact)
