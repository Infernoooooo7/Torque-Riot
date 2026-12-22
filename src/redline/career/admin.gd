class_name RedlineAdmin
## The owner's login (Hub > Owner). The source is public, so nothing here opens it: setting up a
## device needs the owner key, of which only a hash is known; the login itself is kept on the device
## as a salted, slow hash. Signed in lasts until Sign out or the app closes. Never log or report
## anything the owner types. Limits of a check that runs on the player's own phone: DECISIONS.md.

const PATH := "user://redline_owner.cfg"
const KEY_HASH := "5e17bb684740628a71ecb9cade14bcd6925a4e24201b8198fbc8eca32c3a814b"
const KEY_PREFIX := "torque-riot-owner:"
const KEY_LENGTH := 25  ## 5 groups of 5
const PASSWORD_MIN := 8
const FIELD_MAX := 128  ## characters taken from any field
const ITERATIONS := 100_000  ## PBKDF2-HMAC-SHA256; about 200 ms on a fast core
const ITERATIONS_LIMIT := 5_000_000  ## a damaged file must not freeze the login
const SALT_BYTES := 16
const HASH_BYTES := 32
const TRIES := 5
const WAIT_S := 30.0
const FILE_VERSION := 1

const WRONG_KEY := "That owner key is not right."
const WRONG_LOGIN := "Wrong login name or password."
const NEEDS_NAME := "Type a login name."
const SHORT_PASSWORD := "The password needs at least %d characters."
const DIFFERENT := "The two passwords are not the same."
const NOT_SAVED := "Could not save the login on this phone."

static var path: String = PATH  ## tests: another file
static var key_hash: String = KEY_HASH  ## tests: the hash of their own made-up key
static var iterations: int = ITERATIONS
static var now: Callable = Time.get_unix_time_from_system  ## tests: a fake clock
static var busy: bool = false  ## a password is being checked

static var _in: bool = false

static func signed_in() -> bool:
	return _in

static func sign_out() -> void:
	_in = false

static func is_set_up() -> bool:
	return not _login(_load()).is_empty()

# ------------------------------------------------------------------ actions ("" = done, else a message)

## First use on a device, and "Forgot password". Signs in.
static func set_up(key: String, login: String, password: String, again: String) -> String:
	if busy:
		return ""
	var problem := new_login_problem(login, password, again)
	if not problem.is_empty():
		return problem
	if wait_left() > 0.0:
		return wait_text()
	_count_try()
	if not key_ok(key):
		return wait_text() if wait_left() > 0.0 else WRONG_KEY
	return await _store(login, password)

static func sign_in(login: String, password: String) -> String:
	if busy:
		return ""
	var problem: String = await _check(login, password)
	if problem.is_empty():
		_in = true
	return problem

static func change_password(login: String, old: String, password: String, again: String) -> String:
	if busy:
		return ""
	var problem := new_login_problem(login, password, again)
	if problem.is_empty():
		problem = await _check(login, old)
	return problem if not problem.is_empty() else await _store(login, password)

static func new_login_problem(login: String, password: String, again: String) -> String:
	if _name(login).is_empty():
		return NEEDS_NAME
	if password.length() < PASSWORD_MIN:
		return SHORT_PASSWORD % PASSWORD_MIN
	return "" if password == again else DIFFERENT

## Seconds until another try is allowed.
static func wait_left() -> float:
	var d := _load()
	if _int(d, "tries") < TRIES:
		return 0.0
	var passed := float(now.call()) - float(_int(d, "since"))
	return WAIT_S if passed < 0.0 else maxf(0.0, WAIT_S - passed)

static func wait_text() -> String:
	return "Too many wrong tries. Wait %d s." % ceili(wait_left())

# ------------------------------------------------------------------ key and password

static func normalize_key(text: String) -> String:
	var out := ""
	for ch in text.left(FIELD_MAX).to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out

static func key_ok(text: String) -> bool:
	var k := normalize_key(text)
	if k.length() != KEY_LENGTH:
		return false
	return Crypto.new().constant_time_compare(key_hash.hex_decode(), (KEY_PREFIX + k).sha256_buffer())

## PBKDF2-HMAC-SHA256, one 32-byte block (RFC 8018).
static func pbkdf2(password: PackedByteArray, salt: PackedByteArray, rounds: int) -> PackedByteArray:
	var crypto := Crypto.new()
	var first := salt.duplicate()
	first.append_array([0, 0, 0, 1])
	var u := crypto.hmac_digest(HashingContext.HASH_SHA256, password, first)
	var acc := u.to_int64_array()
	for i in rounds - 1:
		u = crypto.hmac_digest(HashingContext.HASH_SHA256, password, u)
		var w := u.to_int64_array()
		acc[0] ^= w[0]
		acc[1] ^= w[1]
		acc[2] ^= w[2]
		acc[3] ^= w[3]
	return acc.to_byte_array()

static func _name(login: String) -> String:
	return login.strip_edges().to_lower().left(FIELD_MAX)

## The slow hash on a worker thread, so the menu keeps moving.
static func _derive(login: String, password: String, salt: PackedByteArray, rounds: int) -> PackedByteArray:
	busy = true
	var out: Array[PackedByteArray] = [PackedByteArray()]
	var pw := password.left(FIELD_MAX).to_utf8_buffer()
	var full_salt := salt.duplicate()
	full_salt.append_array(_name(login).to_utf8_buffer())
	var task := WorkerThreadPool.add_task(func() -> void: out[0] = pbkdf2(pw, full_salt, rounds))
	var tree := Engine.get_main_loop() as SceneTree
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	busy = false
	return out[0]

static func _check(login: String, password: String) -> String:
	if wait_left() > 0.0:
		return wait_text()
	var l := _login(_load())
	if l.is_empty() or password.is_empty():
		return WRONG_LOGIN
	_count_try()  # before the answer: closing the app mid-check does not give the try back
	var h: PackedByteArray = await _derive(login, password, l["salt"], l["rounds"])
	if Crypto.new().constant_time_compare(l["hash"], h):
		_clear_tries()
		return ""
	return wait_text() if wait_left() > 0.0 else WRONG_LOGIN

static func _store(login: String, password: String) -> String:
	var salt := Crypto.new().generate_random_bytes(SALT_BYTES)
	var rounds := iterations
	var h: PackedByteArray = await _derive(login, password, salt, rounds)
	# A new file: the wrong tries go too.
	if not RedlineSave.write_json(path, {"version": FILE_VERSION, "salt": salt.hex_encode(), "rounds": rounds, "hash": h.hex_encode()}):
		return NOT_SAVED
	_in = true
	return ""

# ------------------------------------------------------------------ the file: {"version", "salt", "hash", "rounds", "tries", "since"}

static func _load() -> Dictionary:
	var d: Variant = RedlineSave.read_json(path)
	return d if d is Dictionary else {}

static func _hex(v: Variant, bytes: int) -> PackedByteArray:
	var s := str(v)
	if s.length() != bytes * 2:
		return PackedByteArray()
	for ch in s:
		if not "0123456789abcdef".contains(ch):
			return PackedByteArray()
	return s.hex_decode()

static func _int(d: Dictionary, key: String) -> int:
	var v: Variant = d.get(key, 0)
	return int(v) if (v is int or (v is float and is_finite(v))) else 0

static func _login(d: Dictionary) -> Dictionary:
	var salt := _hex(d.get("salt", ""), SALT_BYTES)
	var h := _hex(d.get("hash", ""), HASH_BYTES)
	var rounds := _int(d, "rounds")
	if salt.is_empty() or h.is_empty() or rounds < 1 or rounds > ITERATIONS_LIMIT:
		return {}
	return {"salt": salt, "hash": h, "rounds": rounds}

static func _count_try() -> void:
	var d := _load()
	var n := _int(d, "tries")
	d["tries"] = 1 if n >= TRIES else n + 1  # the wait is over: count again
	d["since"] = float(now.call())
	RedlineSave.write_json(path, d)

static func _clear_tries() -> void:
	var d := _load()
	d.erase("tries")
	d.erase("since")
	RedlineSave.write_json(path, d)
