class_name ShaderDeck
extends Resource
## Every shader the two games draw with, and on what kind of mesh (2.14.0). data/shader_deck.tres is built by
## scripts/build_shader_deck.sh from what the test robot met in every page, mode, map and circuit.

@export var looks: Array[Dictionary] = []  ## see ShaderLook
@export var shape_of: PackedInt32Array  ## for each look: which of `shapes` it is mostly drawn on (with a default it is empty in an export)
@export var shapes: Array[Dictionary] = []  ## one triangle per kind of mesh, as ArrayMesh keeps its surfaces
