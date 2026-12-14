class_name Library
extends RefCounted
## The player's own terminals and shifts, one JSON file each: user://layouts/*.json (the saved form
## of TerminalLayout) and user://scenarios/*.json (CustomShift). Each file holds its name; the file
## name is made from it, so two names that differ only in case or odd characters are the same item.
## A custom shift's high scores are beside it, in user://scenarios/scores.

const LAYOUTS := "layouts"
const SCENARIOS := "scenarios"
const STANDARD := "Standard hall"  ## the game's own terminal: no file, always there
const NAME_LENGTH := 28

static var root := "user://"


## The saved items' names, A to Z.
static func names(kind: String) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(root + kind):
		return out
	for file in DirAccess.get_files_at(root + kind):
		if file.ends_with(".json"):
			var data := _read("%s%s/%s" % [root, kind, file])
			if data.has("name"):
				out.append(str(data.name))
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


static func has(kind: String, title: String) -> bool:
	return FileAccess.file_exists(path_of(kind, title)) or (kind == LAYOUTS and _slug(title) == _slug(STANDARD))


## The saved item, or {} when there is none or its file is broken.
static func fetch(kind: String, title: String) -> Dictionary:
	return _read(path_of(kind, title))


static func store(kind: String, title: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(root + kind)
	var file := FileAccess.open(path_of(kind, title), FileAccess.WRITE)
	if file == null:
		push_warning("cannot write %s" % path_of(kind, title))
		return false
	var saved := data.duplicate(true)
	saved.name = title
	file.store_string(JSON.stringify(saved, "\t"))
	return true


static func remove(kind: String, title: String) -> void:
	DirAccess.remove_absolute(path_of(kind, title))
	if kind == SCENARIOS:
		for path in [scores_path(title), "%s%s/scores/%s.json" % [root, SCENARIOS, _slug(title)]]:  # and the one before protocols
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)


static func path_of(kind: String, title: String) -> String:
	return "%s%s/%s.json" % [root, kind, _slug(title)]


static func scores_path(title: String) -> String:
	DirAccess.make_dir_recursive_absolute(root + SCENARIOS + "/scores")
	return "%s%s/scores/%s_protocols.json" % [root, SCENARIOS, _slug(title)]


## What the player typed, as a name: no spaces round it, not too long.
static func clean_name(text: String) -> String:
	return text.strip_edges().left(NAME_LENGTH).strip_edges()


## base, or "base 2", "base 3" ... when it is taken.
static func unique_name(kind: String, base: String) -> String:
	var title := clean_name(base)
	var n := 1
	while has(kind, title):
		n += 1
		title = "%s %d" % [base.left(NAME_LENGTH - 4).strip_edges(), n]
	return title


## What is wrong with a name for a new item, or "".
static func name_error(kind: String, title: String, current := "") -> String:
	if title == "":
		return "Type a name"
	if has(kind, title) and (current == "" or _slug(title) != _slug(current)):
		return "\"%s\" is taken: type another name" % title
	return ""


## The terminal of that name in its saved form; {} for the standard hall.
static func terminal(title: String) -> Dictionary:
	if title == "" or title == STANDARD:
		return {}
	return fetch(LAYOUTS, title)


## Why a terminal cannot be played, or "".
static func terminal_error(title: String) -> String:
	if title == "" or title == STANDARD:
		return ""
	var layout := TerminalLayout.from_dict(fetch(LAYOUTS, title))
	if layout == null:
		return "The terminal \"%s\" is gone: choose another one" % title
	if not layout.problems().is_empty():
		return "The terminal \"%s\" is not finished: edit it first" % title
	return ""


static func _slug(title: String) -> String:
	return "my-" + clean_name(title).to_lower().validate_filename().replace(" ", "-")


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}
