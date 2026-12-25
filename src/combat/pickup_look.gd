class_name PickupLook
## What crates, shields and bolts are made of (src/shaders/pickup.gdshader): one shader for all of them.

const SHADER: Shader = preload("res://src/shaders/pickup.gdshader")

## `edge`: the colour it gleams in where it turns away from the eye (EdgeLight.pickup says how brightly).
static func make(body: Color, edge: Color, lamp: Color = Color.BLACK, energy: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = "pickup"
	m.shader = SHADER
	m.set_shader_parameter(&"body", body)
	m.set_shader_parameter(&"edge", edge)
	m.set_shader_parameter(&"lamp", lamp)
	m.set_shader_parameter(&"energy", energy)
	return m

static func metal(m: ShaderMaterial, metallic: float, roughness: float, gloss: float = 0.5) -> ShaderMaterial:
	m.set_shader_parameter(&"metallic", metallic)
	m.set_shader_parameter(&"roughness", roughness)
	m.set_shader_parameter(&"gloss", gloss)
	return m
