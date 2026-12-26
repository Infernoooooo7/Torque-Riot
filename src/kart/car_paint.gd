class_name CarPaint
extends ShaderMaterial
## The paint of one car built for RIOT, in any finish the garage sells (car_paint.gdshader): one shader for them all,
## so no finish makes the phone compile another.

const SHADER: Shader = preload("res://src/kart/car_paint.gdshader")
const FLAKES := "res://assets/textures/cars/flake_normal.png"
const COAT := "res://assets/textures/cars/paint_"  ## what every lacquer has, in both games
const PANELS := "res://assets/textures/rusty_metal_02/rusty_metal_02_"  ## the scrap kart is painted over these

var color: Color:
	set(v):
		color = v
		set_shader_parameter(&"paint", v)
var metallic: float:
	set(v):
		metallic = v
		set_shader_parameter(&"metallic", v)
var roughness: float:
	set(v):
		roughness = v
		set_shader_parameter(&"roughness", v)
var clearcoat: float:  ## 0 = none
	set(v):
		clearcoat = v
		set_shader_parameter(&"coat", v)
var flake: float:  ## metal flakes under the coat; the scrap kart has rust instead
	set(v):
		flake = 0.0 if rusty else v
		set_shader_parameter(&"flake", flake)
var rusty: bool = false

func _init(p_rusty: bool = false) -> void:
	resource_name = "paint"
	shader = SHADER
	rusty = p_rusty
	set_shader_parameter(&"paint_normal", load(COAT + "normal.png"))
	set_shader_parameter(&"paint_orm", load(COAT + "orm.png"))
	if rusty:
		set_shader_parameter(&"panels", true)
		set_shader_parameter(&"panel_color", load(PANELS + "albedo.jpg"))
		set_shader_parameter(&"panel_bumps", load(PANELS + "normal.jpg"))
		set_shader_parameter(&"panel_orm", load(PANELS + "orm.jpg"))
	else:
		set_shader_parameter(&"flakes", load(FLAKES))
