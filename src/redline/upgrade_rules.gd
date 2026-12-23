class_name RedlineUpgradeRules
extends Resource
## Upgrade paths, what a level is worth, and what it costs (data/redline/upgrades.tres).
## Typed Arrays, not Packed*Array (exported builds lose those; see GarageOptions).

@export var ids: Array[String] = []  ## order = index sent over LAN
@export var names: Array[String] = []
@export var blurbs: Array[String] = []
@export var max_level: int = 5
@export_group("Gain at max level (fraction of the stock value; levels scale linearly)")
@export var top_speed: Array[float] = []
@export var accel: Array[float] = []  ## share taken off the 0-100 time
@export var grip: Array[float] = []
@export var brake: Array[float] = []
@export var nitro_capacity: Array[float] = []
@export var nitro_speed: Array[float] = []
@export var mass: Array[float] = []  ## share of the mass removed
@export_group("Cost")
@export var base_cost: Array[int] = []  ## level 1 of each path on a tier-D car
@export var level_cost_growth: float = 1.7
@export var tier_cost: Array[float] = []  ## multiplier by RedlineCarSpec.TIERS index
@export_group("Rating")
@export var rating_top_speed: float = 1.0  ## points per km/h
@export var rating_accel: float = 0.0  ## points per (100 / 0-100 time)
@export var cornering: float = 1.0  ## every car corners this much harder than its spec: thumbs need the room (2.0.7)
@export var rating_grip: float = 0.0  ## points per g
@export var rating_nitro: float = 0.0  ## points per (s * km/h)
@export var rating_brake: float = 0.0  ## points per g
