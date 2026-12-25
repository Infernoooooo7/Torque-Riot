class_name TestCase
extends Node
## Base class for tests. Methods named test_* run in declaration order; they may await.
## A test fails if any assert fails or if the engine logs an error while it runs
## (unless expect_errors() was called).

var _failures: PackedStringArray = []
var _allowed_errors: int = 0

## Per-test time limit in seconds (the runner uses the larger of this and --timeout).
var timeout_s: float = 0.0

## Called before/after each test method. Override as needed.
func before_each() -> void:
	pass

func after_each() -> void:
	pass

func fail(msg: String) -> void:
	_failures.append(msg)

func assert_true(cond: bool, msg: String = "") -> void:
	if not cond:
		fail("expected true" + _suffix(msg))

func assert_false(cond: bool, msg: String = "") -> void:
	if cond:
		fail("expected false" + _suffix(msg))

func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		fail("expected %s, got %s%s" % [var_to_str(expected), var_to_str(actual), _suffix(msg)])

func assert_ne(actual: Variant, unexpected: Variant, msg: String = "") -> void:
	if typeof(actual) == typeof(unexpected) and actual == unexpected:
		fail("did not expect %s%s" % [var_to_str(actual), _suffix(msg)])

func assert_near(actual: float, expected: float, eps: float, msg: String = "") -> void:
	if absf(actual - expected) > eps:
		fail("expected %f ± %f, got %f%s" % [expected, eps, actual, _suffix(msg)])

func assert_gt(actual: float, bound: float, msg: String = "") -> void:
	if not actual > bound:
		fail("expected > %f, got %f%s" % [bound, actual, _suffix(msg)])

func assert_lt(actual: float, bound: float, msg: String = "") -> void:
	if not actual < bound:
		fail("expected < %f, got %f%s" % [bound, actual, _suffix(msg)])

## Allow `count` engine errors during the current test (e.g. testing error paths).
func expect_errors(count: int = 1) -> void:
	_allowed_errors += count

## Wait for `n` physics ticks.
func physics_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _suffix(msg: String) -> String:
	return "" if msg.is_empty() else " (" + msg + ")"

## How dark one of BakedAO's strips lies at each of its corners: the vertex alpha times the falloff across UV.x.
static func strip_darkness(mi: MeshInstance3D) -> PackedFloat32Array:
	var arr := mi.mesh.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var fall := ((mi.material_override as StandardMaterial3D).albedo_texture as GradientTexture1D).gradient
	var out := PackedFloat32Array()
	for i in cols.size():
		out.append(cols[i].a * fall.sample((arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[i].x if arr[Mesh.ARRAY_TEX_UV] != null else 0.0).a)
	return out
