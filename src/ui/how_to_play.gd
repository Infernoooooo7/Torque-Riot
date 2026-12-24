extends Screen
## "How to play" card (owner play-test: a new player didn't know crates or the pistol). Shown over
## the first Practice matches and from Pause. Practice pauses while it is open.

const TIPS: PackedStringArray = [
	"DRIVE: Touch anywhere at the bottom left and push. The kart goes where you point. Pull back to brake.",
	"FIRE: Always shoots your Scrap Pistol. Drive through a GREEN LIGHT BEAM to grab a crate weapon.",
	"RED DRUMS: Shoot them when a rival is close. Ram them and they blow up on you.",
	"REAR AND FIRE: Every weapon also fires backwards. Great when somebody chases you.",
	"DRIFT: Hold through a turn, let go for a boost. Longer drifts = bigger boost.",
	"ARMOUR: You have two plates, and the second hit smashes you. Smash others to score; the leader wears the Crown (+2).",
]

var tips: PackedStringArray = TIPS  ## REDLINE brings its own (2.0)
const COLUMNS := 2
var pauses: bool = true

func _init() -> void:
	title_text = "How to play"
	overlay = true
	process_mode = Node.PROCESS_MODE_ALWAYS

func build() -> void:
	if back_button != null:
		back_button.visible = false
	var grid := GridContainer.new()  # one card per tip: its first words are the title
	grid.columns = COLUMNS
	grid.theme_type_variation = "MenuCardGrid"
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	for i in tips.size():
		var at := tips[i].find(": ")
		if tips[i].left(at) != tips[i].left(at).to_upper():
			at = -1  # only "DRIFT: ..." is a title
		var card := UiKit.group(grid, tips[i].left(1) + tips[i].substr(1, at - 1).to_lower() if at > 0 else "", "TipCard%d" % i)
		var l := UiKit.label(card, tips[i].substr(at + 2) if at > 0 else tips[i], "Tip%d" % i)
		l.custom_minimum_size.x = 0
	UiKit.button(UiKit.footer(self), "Let's go", close, "Go", "MenuPlayButton")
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
