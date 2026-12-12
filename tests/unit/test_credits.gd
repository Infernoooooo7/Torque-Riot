extends TestCase
## M0-06: CREDITS.md is generated from the ledger and lists every entry.

func test_credits_lists_every_entry() -> void:
	var md := LicenseCheck.credits_markdown("res://assets/licenses.json")
	var ledger: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/licenses.json"))
	for e: Dictionary in ledger["entries"]:
		assert_true(md.contains(str(e.get("name", e["path"]))), "name of " + str(e["path"]))
		assert_true(md.contains(str(e["author"])), "author of " + str(e["path"]))

func test_committed_credits_up_to_date() -> void:
	var md := LicenseCheck.credits_markdown("res://assets/licenses.json")
	assert_eq(FileAccess.get_file_as_string("res://CREDITS.md"), md,
		"run license_check_cli.gd -- --credits")
