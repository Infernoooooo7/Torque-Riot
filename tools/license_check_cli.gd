extends SceneTree
## godot --headless --path . --script res://tools/license_check_cli.gd -- [--credits]
## Exits 1 if the ledger has problems. --credits rewrites CREDITS.md from the ledger.

func _initialize() -> void:
	var problems := LicenseCheck.find_problems("res://assets", "res://assets/licenses.json")
	for p in problems:
		printerr("LICENSE: ", p)
	if OS.get_cmdline_user_args().has("--credits"):
		var f := FileAccess.open("res://CREDITS.md", FileAccess.WRITE)
		f.store_string(LicenseCheck.credits_markdown("res://assets/licenses.json"))
		f.close()
		print("CREDITS.md written")
	print("license check: %d problem(s)" % problems.size())
	quit(1 if problems.size() > 0 else 0)
