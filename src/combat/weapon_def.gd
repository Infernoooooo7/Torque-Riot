class_name WeaponDef
extends Resource
## One Scrap Crate weapon (SPEC §4). Behaviour lives in src/combat/weapons/<id>.gd; every number here.

@export var id: StringName
@export var display_name: String
@export var rarity_weight: float = 1.0  ## relative crate odds
@export var hint_forward: String  ## HUD hint for Fire
@export var hint_rear: String  ## HUD hint for Rear + Fire
@export var use_callout: String  ## big HUD line when you use it: says what just happened
@export var automatic: bool = false  ## holding Fire keeps shooting at the weapon's cadence
@export_group("Gun (race crates, 0.12.2)")
@export var gun: bool = false  ## loads into the roof turret: `magazine` rounds at `duration` cadence, then gone
@export var rarity: String = ""  ## common | rare | epic | legendary | mythic (HUD colour, callout)
@export var damage_plates: float = 0.2  ## share of a plate per round/pellet (chips = share x the mode's chips per plate; 1 = a whole plate)
@export var pellets: int = 1  ## rounds per shot (shotgun)
@export_group("Numbers")
@export var speed: float = 0.0  ## m/s (projectiles) or dash speed
@export var range: float = 0.0  ## m (hitscan reach, lob distance)
@export var radius: float = 0.0  ## m (splash, trigger, cone half-angle in deg for hitscan)
@export var count: int = 1  ## shells, mines, rivets
@export var duration: float = 0.0  ## s (shield, decoy, flight time)
@export var arm_time: float = 0.0  ## s before mines/bait can trigger
@export var lifetime: float = 0.0  ## s an entity stays in the world
@export var rear_range: float = 0.0
@export var rear_radius: float = 0.0
@export var rear_duration: float = 0.0
@export var magazine: int = 0  ## rounds before a reload (Scrap Pistol); 0 = no magazine
@export var reload_time: float = 0.0  ## s
@export_group("Spread (turret)")
@export var spread_base: float = 0.0  ## deg either side, rested and still
@export var spread_per_shot: float = 0.0  ## deg added by each shot (bloom)
@export var spread_max: float = 0.0  ## deg cap on the bloom
@export var spread_recover: float = 0.0  ## deg/s the bloom settles once the trigger rests
@export var spread_recover_delay: float = 0.0  ## s after the last shot before the bloom settles
@export var spread_move: float = 0.0  ## deg extra at top speed
@export var hit_radius: float = 1.0  ## m: a round passing this close to a car's centre hits it
