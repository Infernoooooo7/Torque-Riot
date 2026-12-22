class_name RedlineCareerHarness
## A clean REDLINE career for a test: scratch files, signed out, a made-up owner key and random
## passwords (none are written down anywhere).

const CAREER := "user://t_redline.cfg"
const OWNER := "user://t_redline_owner.cfg"
const LOGIN := "user://t_redline_login.cfg"
const FAST_ROUNDS := 50
const FILES: Array[String] = [CAREER, OWNER, LOGIN]

static func fresh() -> void:
	for f in FILES:
		for end: String in ["", ".tmp", ".bad"]:
			DirAccess.remove_absolute(f + end)
	reopen()

## As after an app restart: nothing in memory, signed out.
static func reopen() -> void:
	RedlineAdmin.sign_out()
	RedlineAdmin.path = LOGIN
	RedlineAdmin.iterations = FAST_ROUNDS
	RedlineAdmin.now = Time.get_unix_time_from_system
	RedlineProfile.use_paths(CAREER, OWNER)

static func restore() -> void:
	fresh()
	RedlineAdmin.key_hash = RedlineAdmin.KEY_HASH
	RedlineAdmin.iterations = RedlineAdmin.ITERATIONS
	Redline.pending = {}

## A random 25-character key in groups of five; its hash is the expected one from now on.
static func make_key() -> String:
	var raw := Crypto.new().generate_random_bytes(13).hex_encode().to_upper().left(RedlineAdmin.KEY_LENGTH)
	RedlineAdmin.key_hash = (RedlineAdmin.KEY_PREFIX + raw).sha256_text()
	var groups: PackedStringArray = []
	for i in 5:
		groups.append(raw.substr(i * 5, 5))
	return "-".join(groups)

static func make_password() -> String:
	return Crypto.new().generate_random_bytes(8).hex_encode()

static func give(credits: int) -> void:
	RedlineProfile.save().data["credits"] = credits

static func button(root: Node, node_name: String) -> BaseButton:
	return root.find_child(node_name, true, false) as BaseButton

static func press(root: Node, node_name: String) -> bool:
	var b := button(root, node_name)
	if b == null or b.disabled or not b.is_visible_in_tree():
		return false
	if b.toggle_mode and not b.button_pressed:
		b.button_pressed = true
	b.pressed.emit()
	return true

static func texts(root: Node) -> String:
	var out := ""
	for n in root.find_children("*", "", true, false):
		if (n is Label or n is Button) and (n as Control).is_visible_in_tree():
			out += str(n.get("text")) + "\n"
	return out
