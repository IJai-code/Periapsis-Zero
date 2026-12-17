extends SceneTree
## Build tool (scripts/godot-split-pack.mjs runs it): writes the web game's
## two packs from a manifest of files already extracted from the exported
## one. The first holds the title and Home; the second, the rest, follows
## in the background (Flow streams it). Uses the engine's own pack writer,
## so the format is always the engine's.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	# The later pack first: the first carries its name and exact size (so a
	# copy kept from an earlier visit is known whole).
	for part in ["later", "first"]:
		if part == "first":
			var mark := FileAccess.open(String(m["mark"]), FileAccess.WRITE)
			mark.store_string('[pack]\nfile="%s"\nbytes=%d\nsize=%d\n' % [String(m["later_out"]).get_file(), FileAccess.open(m["later_out"], FileAccess.READ).get_length(), int(m["later_bytes"])])
			mark.close()
		var pk := PCKPacker.new()
		var err := pk.pck_start(m[part + "_out"])
		if err != OK:
			printerr("SPLIT cannot start ", m[part + "_out"], " ", err)
			quit(1)
			return
		for e: Array in m[part]:
			pk.add_file("res://" + String(e[0]), String(e[1]))
		pk.flush(false)
		print("SPLIT ", part, " ", m[part].size(), " files")
	quit()
