class_name ShaderKeep
extends Node
## Holds one material of every look in the deck for as long as the game runs (2.14.0). With its last material the engine
## lets a shader go, and every pipeline built for it: each match built the same 400 again. After an update ShaderPrep
## has made them all. On later starts this node makes one a frame, while a menu is open and at rest, and then goes.

static var held: Array[Material] = []

## Only once they are all in the phone's storage: reading one takes a few milliseconds, compiling it far longer.
static func wanted() -> bool:
	return held.size() < _looks().size() and ShaderPrep.stored() >= _looks().size()

static func begin(tree: SceneTree) -> void:
	if DisplayServer.get_name() != "headless" and wanted() and not tree.root.has_node(^"ShaderKeep"):
		var k := ShaderKeep.new()
		k.name = "ShaderKeep"
		tree.root.add_child.call_deferred(k)

var _all: Array[Dictionary] = _looks()

static func _looks() -> Array[Dictionary]:
	return (load(ShaderPrep.DECK) as ShaderDeck).looks

func _process(_delta: float) -> void:
	if held.size() >= _all.size():
		queue_free()
	elif get_tree().current_scene is Screen and not Transition.busy:
		held.append(ShaderPrep.start(_all[held.size()]))
