class_name RedlineCarSpec
extends Resource
## One REDLINE car (2.0): an original full-size road/race car. Stock numbers only; upgrades and the
## numbers physics uses come from RedlineUpgrades.stats(). One .tres per car in data/redline/cars/.

const TIERS: Array[String] = ["D", "C", "B", "A", "S"]

@export var id: StringName
@export var display_name: String
@export var tier: String = "D"
@export var body_type: String = ""  ## "Hot hatch", "Muscle coupe", "Hypercar"... shown in the showroom
@export_multiline var tagline: String = ""
@export var order: int = 0  ## showroom order; also the index sent over LAN (never reuse one)
@export var price: int = 0  ## credits; 0 = owned from the start
@export var model: String = ""  ## res:// .glb (docs/redline/CONTRACT.md, "Car model")
@export var engine_voice: String = "v8_crossplane"  ## data/engines/<id>.tres
@export var default_paint: Color = Color(0.7, 0.05, 0.04)
@export var roof: Vector3 = Vector3.ZERO  ## highest point over the cabin, where a patrol car's lamps stand (tools/models/bake_far.gd)
@export_group("Stock performance")
@export var top_speed_kmh: float = 210.0  ## without nitro, as the speedometer shows it
@export var accel_0_100: float = 6.0  ## s
@export var grip: float = 1.0  ## 1 = reference tyre; lateral g the car holds
@export var brake_g: float = 1.1
@export var nitro_capacity: float = 2.5  ## s of nitro from a full tank
@export var nitro_kmh: float = 40.0  ## km/h nitro adds to top speed
@export var mass: float = 1300.0  ## kg
@export var drift: float = 0.5  ## 0 = planted, 1 = slides at a touch
@export var gears: int = 6
@export var drive: String = "RWD"  ## FWD / RWD / AWD (display, wheelspin look)
