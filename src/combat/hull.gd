class_name Hull
extends RefCounted
## Per-kart combat state, host-authoritative (SPEC §1): armour plates, shields, smashed/respawn.

var max_plates: int = 2
var plates: int = 2
var smashed: bool = false
var respawn_left: float = 0.0
var shield_left: float = 0.0  ## full shield (spawn shield, Bulwark Plate)
var ram_shield_left: float = 0.0  ## Bulwark only: ramming while > 0 smashes
var rear_shield_left: float = 0.0  ## Bulwark rear use
var reflect_ready: bool = false  ## rear shield reflects one projectile
var weapon: StringName = &""
var last_smashed_by: int = -1  ## kart id, for "Best Revenge"
var steal_ready: bool = false  ## Wreck Echo: one point steal available during this death
var eliminated: bool = false  ## out of lives: spectates until the round ends
var shield_hp: float = 0.0  ## shield bar 0..1 from shield pickups: absorbs one hit (or 3 pistol chips)
var chips: int = 0  ## Scrap Pistol chips on the current plate (mirrored on every peer)
var chip_tick: int = 0  ## host tick of the last chip
var mag_size: int = 0  ## Scrap Pistol magazine
var ammo: int = 0
var reload_left: float = 0.0  ## s until the magazine is full again
var gun_ammo: int = 0  ## rounds left in a crate gun (0.12.2); the gun is dropped at 0

func reset(p_plates: int) -> void:
	max_plates = p_plates
	plates = p_plates
	smashed = false
	respawn_left = 0.0
	rear_shield_left = 0.0
	ram_shield_left = 0.0
	reflect_ready = false
	weapon = &""
	gun_ammo = 0
	shield_hp = 0.0
	chips = 0
	ammo = mag_size
	reload_left = 0.0

func is_shielded() -> bool:
	return shield_left > 0.0

func tick(delta: float) -> void:
	shield_left = maxf(0.0, shield_left - delta)
	ram_shield_left = maxf(0.0, ram_shield_left - delta)
	rear_shield_left = maxf(0.0, rear_shield_left - delta)
	if rear_shield_left <= 0.0:
		reflect_ready = false
	if smashed:
		respawn_left = maxf(0.0, respawn_left - delta)
	if reload_left > 0.0:
		reload_left = maxf(0.0, reload_left - delta)
		if reload_left <= 0.0:
			ammo = mag_size
