class_name ThermalRules
extends Resource
## Heat guard tuning (data/thermal_rules.tres): which Android thermal statuses limit the frame rate,
## to what, and how long the phone must stay cooler before the cap climbs back.

@export var moderate_status: int = 2  ## PowerManager.THERMAL_STATUS_MODERATE: first limiting level
@export var severe_status: int = 3  ## THERMAL_STATUS_SEVERE: this and hotter use severe_cap
@export var moderate_cap: int = 90  ## at most this many fps while MODERATE (nearest panel mode at or below)
@export var floor_cap: int = 60  ## MODERATE never limits below this
@export var severe_cap: int = 60  ## SEVERE or hotter
@export var cooldown_s: float = 20.0  ## a cooler reading must last this long before the cap steps back up
@export var poll_s: float = 3.0  ## seconds between thermal status reads (a JNI call; never per frame)
