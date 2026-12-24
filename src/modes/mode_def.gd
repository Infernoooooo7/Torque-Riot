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
@export var crate_respawn: float = 12.0
@export var crate_pool: Array[String] = []  ## weapons this mode's crates drop (overrides the lobby's list); [] = lobby/all
@export var crate_pickup_radius: float = 1.8
@export var crown_bonus: int = 2  ## points for smashing the Bounty Crown holder (SPEC §5.2)
@export var ghost_touch_radius: float = 1.8  ## m, Wreck Echo steal reach
@export_group("Crew Brawl")
@export var teams: int = 2  ## 2–4
@export_group("Beacon Hold")
@export var beacon_countdown: float = 60.0  ## s each player must hold the beacon
@export var holder_speed_mult: float = 0.85  ## holder is 15% slower
@export var beacon_pickup_radius: float = 2.2
@export var beacon_drop_cooldown: float = 1.0  ## s before the dropper can grab it again
@export_group("Stretch modes")
@export var lives_default: int = 0  ## lives when the lobby leaves Lives at 0 (Last Engine, Tick Tock)
@export var crates: bool = true  ## false: no Scrap Crates (Upgrade Ladder, Tick Tock)
@export var wreck_echo: bool = true  ## smashed karts drive on as Wreck Echo ghosts (lobby option "wreck_echo")
@export var aim_assist: bool = true  ## mode allows aim assist (lobby option "aim_assist")
@export var aim_assist_deg: float = 12.0  ## core cone half-angle: the unit of the lock score's angle term (bots' race tolerance too)
@export var aim_assist_range: float = 45.0  ## m
@export var aim_assist_wide_deg: float = 20.0  ## 2026-12-16: rivals out to here can be locked (phone thumbs steer loosely), weighted by angle
@export var aim_assist_dist_weight: float = 0.35  ## lock score added at full range (angle counts more: the car on your line wins, not the nearest)
@export var aim_assist_switch_margin: float = 0.3  ## another rival must score this much better to take a held lock (no flicking)
@export var aim_assist_stick_deg: float = 28.0  ## a held lock survives out to here...
@export var aim_assist_stick_time: float = 0.6  ## ...for this many s after its rival leaves the wide cone
@export var sidearm_hits_per_plate: int = 0  ## 0 = the pistol's own count; Race raises it
@export var sidearm: bool = true  ## mode allows the Scrap Pistol (lobby option "sidearm"; off in Tick Tock)
@export var drums: bool = false  ## fuel drums stand in the yard (2.8; lobby option "drums")
@export var bolt_count: int = 12  ## Bolt Rush: bolts on the ground at once
@export var bolt_pickup_radius: float = 2.0
@export var bolt_scatter: float = 3.0  ## m, dropped bolts land this far from the victim
@export var ladder: Array[String] = []  ## Upgrade Ladder weapons, first to last
@export var tick_restart_delay: float = 2.0  ## Tick Tock: s before a new charge appears
@export_group("Race")
@export var race_countdown: float = 3.0  ## s of red lights before GO (inputs held)
@export var race_laps: int = 3  ## lobby setting "race_laps" overrides
@export var race_finish_grace: float = 20.0  ## s the others get after the winner crosses the line
@export var race_points: PackedInt32Array = PackedInt32Array([10, 8, 6, 5, 4, 3, 2, 1])  ## by finishing place
@export var race_positions_every: float = 0.5  ## s between live position updates (host event)
@export var race_gate_window: float = 30.0  ## m: a gate counts if crossed within this step
@export var race_respawn_lane: float = 3.0
@export var race_weapons_after: float = 3.0  ## s after GO before anyone can fire (no grid massacre)
@export var race_rocket_window: float = 1.0  ## 1.0.21: s before GO: gas pressed from here on and held = rocket start
@export var race_rocket_speed: float = 9.0  ## m/s a rocket start launches the car to
@export var race_wheelspin_s: float = 0.7  ## s a too-early start sits spinning its wheels at GO
@export var draft_bonus: float = 0.08  ## slipstream: +8% top speed
@export var draft_min: float = 3.0  ## m behind the car ahead...
@export var draft_max: float = 16.0  ## ...up to this far
@export var draft_lateral: float = 2.2  ## m off its line at most
@export var draft_min_speed: float = 10.0  ## m/s, both cars
@export var draft_build: float = 0.5  ## s in the tow before it pulls  ## m between karts respawning at the same checkpoint
@export_group("Shield pickups")
@export var shield_pickup_interval: float = 12.0  ## s between new shield pickups (owner request)
@export var shield_pickup_max: int = 2  ## on the ground at once
@export var shield_pickup_radius: float = 2.0  ## m
@export_group("Surface Shots")
@export var zone_life: float = 8.0  ## s
@export var fire_buffer_time: float = 0.3  ## s: a Fire press during a cooldown fires when ready
@export var oil_grip_mult: float = 0.25
@export var tar_speed_mult: float = 0.5
@export var strip_boost_tier: int = 1
@export var rain_grip_mult: float = 0.9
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
