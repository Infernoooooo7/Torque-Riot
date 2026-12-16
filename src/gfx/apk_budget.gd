class_name ApkBudget
extends Resource
## Android APK size budget (data/apk_budget.tres, docs/APK_SIZE.md). Checked without exporting by
## tests/unit/test_apk_budget.gd: the Android presets' exclude filters, the import size limits of the big
## texture groups and the shipped imported-asset total. tools/fix_texture_imports.py writes the limits.

@export var max_apk_mb: float = 165.0  ## release APK, MB (10^6 bytes) (measured with scripts/export.sh android-release)
@export var max_imported_mb: float = 135.0  ## MB: imported assets the Android build ships (.ctex/.scn/...)
@export var android_presets: Array[String] = []  ## export preset names that must carry the excludes
@export var excluded_globs: Array[String] = []  ## exclude_filter entries every Android preset keeps
## Texture size rules, first matching glob wins (res:// paths of the source images): the imported
## texture's longest side is at most limit_px[i]; 0 = no limit for that group (hero maps).
@export var limit_globs: Array[String] = []
@export var limit_px: Array[int] = []
@export var sky_glob: String = "res://assets/hdri/*.hdr"  ## panoramas: VRAM-compressed HDR (ASTC HDR on the phone)
@export var sky_min_width: int = 2048  ## panoramas never shrink below this width

## Longest-side limit for a source texture path: -1 = no rule, 0 = keep full size.
func limit_for(path: String) -> int:
	for i in limit_globs.size():
		if path.matchn(limit_globs[i]):
			return limit_px[i]
	return -1
