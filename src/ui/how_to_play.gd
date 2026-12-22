extends Screen
## "How to play" card (owner play-test: a new player didn't know crates or the pistol). Shown over
## the first Practice matches and from Pause. Practice pauses while it is open.

const TIPS: PackedStringArray = [
	"LEFT THUMB: touch anywhere bottom-left and push — the kart drives where you point. Pull back to brake.",
	"FIRE: always shoots your Scrap Pistol. Drive through a GREEN LIGHT BEAM to grab a crate weapon.",
	"REAR + FIRE: every weapon also fires backwards (Flip-Fire) — great when chased.",
	"DRIFT: hold through a turn, let go for a boost. Longer drifts = bigger boost.",
	"Two armour plates: the second hit smashes you. Smash others to score; the leader wears the Crown (+2).",
]

var tips: PackedStringArray = TIPS  ## REDLINE brings its own (2.0)
var pauses: bool = true

func _init() -> void:
	title_text = "How to play"
	overlay = true
	process_mode = Node.PROCESS_MODE_ALWAYS

func build() -> void:
	if back_button != null:
		back_button.visible = false
	for i in tips.size():
		UiKit.label(body, tips[i], "Tip%d" % i)
	var go := UiKit.button(body, "Let's go", close, "Go", "PrimaryButton")
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if pauses:
		get_tree().paused = true

func close() -> void:
	if pauses and is_inside_tree():
		get_tree().paused = false
	closed.emit()
	queue_free()

func _exit_tree() -> void:
	super._exit_tree()
	if pauses and is_inside_tree():
		get_tree().paused = false
