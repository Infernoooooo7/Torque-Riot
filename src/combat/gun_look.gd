class_name GunLook
extends Resource
## Realism stage 4 (0.14.3): how a gun looks, kicks, flashes, streaks and sounds on the roof turret.
## Presentation only (the shot itself is CombatSystem's). One file per weapon id in data/guns/; any
## weapon without one (brawl items) shows the turret pistol.

const DIR := "res://data/guns/"

@export var id: StringName = &""
@export_group("Model")
@export var model: String = ""  ## baked mesh (assets/models/<scan>/<scan>_prop.res), "" = built from parts
@export var parts: String = ""  ## built extras / whole gun: "mag" (box magazine), "shotgun", "launcher"
@export var model_scale: float = 1.0
@export var model_offset: Vector3 = Vector3.ZERO  ## in barrel space (-Z = forward)
@export var model_rot_deg: Vector3 = Vector3(0, 90, 0)  ## scans point +X: turn the muzzle to -Z
@export var muzzle: Vector3 = Vector3(0, 0, -0.75)  ## barrel space
@export_group("Recoil")
@export var recoil_kick: float = 0.14  ## m the gun slides back per round
@export var recoil_return: float = 1.4  ## m/s
@export var recoil_climb: float = 0.0  ## rad of muzzle climb per round
@export var climb_max: float = 0.0
@export var climb_recover: float = 0.6  ## rad/s
@export_group("Flash")
@export var flash_size: float = 0.45
@export var flash_energy: float = 2.5
@export var flash_range: float = 5.0
@export var flash_color: Color = Color(1.0, 0.75, 0.3)
@export_group("Tracer")
@export var tracer_speed: float = 320.0  ## m/s the round travels (the impact shows on arrival)
@export var tracer_length: float = 3.0
@export var tracer_width: float = 0.05
@export var tracer_color: Color = Color(1.0, 0.85, 0.5, 0.9)
@export_group("Sound")
@export var sound_body: String = "turret_shot"  ## at the shooter
@export var sound_tail: String = "shot_tail"  ## the echo off the surroundings
@export var sound_db: float = 0.0
@export var tail_db: float = -8.0
@export var sound_action: String = ""  ## 1.0.9: the gun's action after a shot ("shotgun_pump", "bolt_cycle")
@export var action_delay: float = 0.35  ## s after the shot
@export_group("Feel (1.0.9)")
@export var camera_kick: float = 0.5  ## 0..2: how hard each round jolts your camera
@export var haptic_ms: int = 8  ## phone buzz per round you fire

static var _cache: Dictionary = {}

static func for_weapon(weapon: StringName) -> GunLook:
	if not _cache.has(weapon):
		var path := DIR + String(weapon) + ".tres"
		_cache[weapon] = load(path) if ResourceLoader.exists(path) else for_weapon(CombatSystem.SIDEARM_ID)
	return _cache[weapon]
