class_name ModeDef
extends Resource
## Rules and timings shared by all modes (SPEC §1, §6, §7). One .tres per mode in data/modes/.

@export var id: StringName
@export var display_name: String
@export var round_time: float = 180.0  ## s
@export var score_limit: int = 0  ## 0 = none
@export var respawn_time: float = 3.0
@export var spawn_shield: float = 2.0
@export var hull_plates: int = 2
@export var smash_points: int = 1
@export var crate_respawn: float = 10.0
@export var crate_pickup_radius: float = 1.8
@export_group("Knockback")
@export var knockback_speed: float = 9.0  ## m/s away from the hit
@export var knockback_up: float = 4.0  ## m/s upward
@export var stun_time: float = 0.5
@export var ram_min_speed: float = 6.0  ## m/s closing speed for a shield ram to count
@export_group("Juice (local presentation only)")
@export var hitstop_ms: float = 50.0
@export var shake_ms: float = 110.0
@export var shake_amplitude: float = 0.12  ## m camera offset
@export var duck_db: float = -6.0
@export var duck_ms: float = 500.0
@export var haptic_hit_ms: int = 40
@export var haptic_smash_ms: int = 90
@export var particle_pool_size: int = 24
@export var kill_feed_size: int = 5
@export var kill_feed_seconds: float = 4.0
