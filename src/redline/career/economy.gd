class_name RedlineEconomy
extends Resource
## What REDLINE races pay (data/redline/economy.tres). Every bonus is a share of the race's prize, so
## the same numbers work from the first event to the last. Typed Arrays (see GarageOptions).

@export var start_credits: int = 0
@export var place_share: Array[float] = []  ## share of the prize by place, 1st first
@export var dnf_share: float = 0.2  ## not finished
@export var clean_share: float = 0.0  ## finished without touching a wall
@export var drift_share_per_100m: float = 0.0
@export var drift_share_max: float = 0.0
@export var near_miss_share: float = 0.0  ## each
@export var near_miss_share_max: float = 0.0
@export var first_win_share: float = 0.0  ## the first win of an event
@export var star_share: float = 0.0  ## each new star
@export var repeat_share: float = 1.0  ## prize of an event you have already won
@export_group("Quick Race and LAN")
@export var quick_prize: float = 0.0  ## a normal race of quick_laps against rivals rated quick_rating
@export var quick_rating: float = 800.0
@export var quick_power: float = 2.0  ## how fast the prize grows with the rivals' rating
@export var quick_laps: float = 2.0
@export var quick_laps_min: float = 0.5  ## limits of the length factor (laps / quick_laps)
@export var quick_laps_max: float = 1.6
@export var difficulty_ids: Array[String] = []
@export var difficulty_factor: Array[float] = []

func difficulty(id: String) -> float:
	var i := difficulty_ids.find(id)
	return difficulty_factor[i] if i >= 0 else 1.0
