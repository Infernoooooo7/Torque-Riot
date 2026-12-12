class_name BoostPad
extends Area3D
## Arena boost strip: any kart ball entering gets the same boost as a drift release (SPEC §3).

const KART_LAYER := 2

@export var tier: int = 2
@export var size: Vector3 = Vector3(4.0, 1.0, 6.0)

func _ready() -> void:
	collision_layer = 0
	collision_mask = KART_LAYER
	monitoring = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	add_child(shape)
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(size.x, size.z)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.9, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.9, 1.0)
	mat.emission_energy_multiplier = 2.0
	plane.material = mat
	mi.mesh = plane
	mi.position.y = 0.02
	add_child(mi)
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	var kart := body.get_parent() as Kart
	if kart != null:
		kart.apply_boost(tier)
