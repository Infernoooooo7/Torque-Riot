class_name RoadsideKind
extends Resource
## One kind of thing beside the road and how it is sown (graphics brief 2, effect 1). Used by RoadsideSet.

@export var what: StringName = &"rocks"  ## a mesh of assets/models/roadside, or a plant of Roadside.CARDS
@export_range(0.0, 200.0, 0.5) var per_100m: float = 6.0  ## how many, both sides together, before the preset thins them
@export var band: Vector2 = Vector2(0.8, 9.0)  ## m beyond the barrier: from .. to, more of them near the road
@export var size: Vector2 = Vector2(0.8, 1.25)  ## scale from .. to
@export var tint_a: Color = Color(0.9, 0.9, 0.9)  ## each is somewhere between the two, and a little lighter or darker
@export var tint_b: Color = Color.WHITE
@export_group("Where")
@export_enum("Anywhere", "Soil", "Paved") var on: int = 0
@export_range(0.0, 60.0, 1.0) var max_slope: float = 32.0  ## degrees: steeper ground stays clear of it
@export var high_to: float = 10000.0  ## m: not above this (a tree line)
@export_range(5.0, 200.0, 1.0) var patch: float = 45.0  ## m: size of the thick and bare stretches (density mask)
@export_range(0.05, 1.0, 0.05) var cover: float = 0.6  ## share of the roadside that has any; 1 = sown evenly
@export_group("Company")
@export var group: Vector2i = Vector2i(1, 1)  ## how many stand together
@export_range(0.0, 8.0, 0.1) var spread: float = 1.5  ## m: how far apart in a group
@export var in_line: bool = false  ## a group stands in a row beside the road and square to it: cones, barriers
@export_group("Look")
@export_range(-0.2, 1.0, 0.01) var sink: float = 0.03  ## m into the ground
@export_range(0.0, 1.0, 0.05) var lean: float = 0.0  ## how far it tilts with the ground
@export_range(0.0, 0.2, 0.005) var sway: float = 0.05  ## m a plant's tip moves in the wind
@export_range(15.0, 250.0, 5.0) var reach: float = 90.0  ## m from the eye where it has shrunk to nothing (HIGH; times prop_reach)
